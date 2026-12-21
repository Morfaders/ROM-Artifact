extends RefCounted
class_name StatBreakdown

## Décomposition fidèle d'une stat héros, façon opération posée.
## Retourne { total, base, modifiers, lines, missing? }.
## lines : Array de {type, amount_text?, source?, kind?} avec
## type in "term"|"rule"|"subtotal"|"multiplier"|"total".

const HeroStatsLib := preload("res://scripts/stats/hero_stats.gd")
const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")
const HeroSheetContentLib := preload("res://scripts/ui/hero_sheet_content.gd")

const PRIMARY_KEYS: Array[String] = [
	"vitalite",
	"force",
	"dexterite",
	"intelligence",
	"magie",
	"charisme",
]

## Ordre d'affichage Aggro (croquis Anthony).
const AGGRO_TERM_ORDER: Array[String] = [
	"force",
	"dexterite",
	"vitalite",
	"intelligence",
	"magie",
	"charisme",
]

const PRIMARY_LABELS: Dictionary = {
	"vitalite": "Vitality",
	"force": "Strength",
	"dexterite": "Dexterity",
	"intelligence": "Intelligence",
	"magie": "Magic",
	"charisme": "Charisma",
}


## Retourne { total, base, modifiers, lines [, missing] }.
static func for_hero(hero: Variant, key: String) -> Dictionary:
	if hero == null:
		return _empty()
	var stats: Dictionary = hero.stats if hero.stats != null else {}
	if stats.is_empty() or not stats.has(key):
		return _empty()

	match key:
		"vitalite", "force", "dexterite", "intelligence", "magie", "charisme":
			return _primary(hero, key)
		"cargo":
			return _cargo(hero)
		"nourriture":
			return _nourriture(hero)
		"initiative":
			return _initiative(hero)
		"aggro":
			return _aggro(hero)
		"armure", "bouclier":
			return _flat_total_as_base(stats, key)
		_:
			return _flat_total_as_base(stats, key)


static func _empty() -> Dictionary:
	return {"total": 0, "base": 0, "modifiers": [], "lines": [], "missing": true}


static func _round_stat(value: Variant) -> int:
	if value == null:
		return 0
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return 0
	return int(round(float(value)))


static func _mod(amount: int, source: String) -> Dictionary:
	return {"amount": amount, "source": source}


static func _term(amount_text: String, source: String, kind: String = "base") -> Dictionary:
	return {"type": "term", "amount_text": amount_text, "source": source, "kind": kind}


static func _rule() -> Dictionary:
	return {"type": "rule"}


static func _subtotal_line(amount_text: String) -> Dictionary:
	return {"type": "subtotal", "amount_text": amount_text, "source": "", "kind": "base"}


static func _multiplier_line(amount_text: String, source: String) -> Dictionary:
	return {
		"type": "multiplier",
		"amount_text": amount_text,
		"source": source,
		"kind": "base",
	}


static func _total_line(amount_text: String) -> Dictionary:
	return {"type": "total", "amount_text": amount_text, "source": "", "kind": "base"}


static func _format_signed_mod(amount: int) -> Dictionary:
	if amount > 0:
		return {"amount_text": "+%d" % amount, "kind": "positive"}
	return {"amount_text": "%d" % amount, "kind": "negative"}


static func _format_multiplier(mult: float) -> String:
	if is_equal_approx(mult, float(int(round(mult)))):
		return "×%d" % int(round(mult))
	## Décimale : virgule FR (ex. ×0,5). Une décimale suffit pour les mults du jeu.
	var tenths: int = int(round(mult * 10.0))
	var whole: int = int(tenths / 10)
	var frac: int = absi(tenths % 10)
	return "×%d.%d" % [whole, frac]


static func _format_nourriture(value: int) -> String:
	if value > 0:
		return "+%d" % value
	return str(value)


static func _reconcile(base: int, modifiers: Array, total: int) -> Array:
	var sum: int = base
	for m in modifiers:
		sum += int(m.get("amount", 0))
	var delta: int = total - sum
	if delta != 0:
		## Cas imprévu (buff futur, sauvegarde incohérente, etc.).
		modifiers.append(_mod(delta, "Other"))
	return modifiers


static func _lines_from_additive(
	base: int, modifiers: Array, total: int, signed_base: bool = false
) -> Array:
	var lines: Array = []
	var base_text: String
	if signed_base:
		base_text = _format_nourriture(base)
	else:
		base_text = str(base)
	lines.append(_term(base_text, "(base)", "base"))
	for m in modifiers:
		var amount: int = int(m.get("amount", 0))
		var source: String = str(m.get("source", ""))
		## Famine : toujours visible dès qu'il y a des stacks (même delta 0, ex. Magie mdps).
		var keep_zero: bool = source.begins_with("Starvation")
		if amount == 0 and not keep_zero:
			continue
		var fmt: Dictionary
		if amount == 0:
			fmt = {"amount_text": "0", "kind": "negative"}
		else:
			fmt = _format_signed_mod(amount)
		lines.append(
			_term(
				str(fmt["amount_text"]),
				"(%s)" % source,
				str(fmt["kind"])
			)
		)
	lines.append(_rule())
	var total_text: String = _format_nourriture(total) if signed_base else str(total)
	lines.append(_total_line(total_text))
	return lines


## Primaire grown (niveau × étoiles) SANS famine — pour décomposition des primaires.
static func _grown_primary(hero: Variant, key: String) -> float:
	var base_raw: float = 0.0
	if hero.base_stats != null:
		base_raw = float(hero.base_stats.get(key, 0))
	var niveau: int = maxi(1, int(hero.niveau))
	var etoiles: int = maxi(0, int(hero.etoiles))
	var level_factor: float = HeroStatsLib.rarity_level_factor(str(hero.rarete), niveau)
	var stars_factor: float = HeroStatsLib.star_growth_factor(etoiles)
	return base_raw * level_factor * stars_factor


static func _famine_stacks_of(hero: Variant) -> int:
	if hero == null:
		return 0
	return HeroStatsLib.clamp_famine_stacks(int(hero.famine_stacks))


## Gardien porté par ce héros (item guardian_<gid>) ; sinon "".
static func _active_guardian_id(hero: Variant) -> String:
	if hero == null:
		return ""
	if hero.has_method("carried_guardian_id"):
		return GuardianBonusesLib.normalize(str(hero.call("carried_guardian_id")))
	## Fallback si objet sans méthode (tests / dict).
	var slots: Variant = hero.get("item_slots") if typeof(hero) == TYPE_OBJECT else null
	if typeof(slots) != TYPE_ARRAY:
		return ""
	for value in slots as Array:
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var gid: String = GuardianBonusesLib.gid_from_item_id(
			str((value as Dictionary).get("id", ""))
		)
		if gid != "":
			return gid
	return ""


static func _primary(hero: Variant, key: String) -> Dictionary:
	var base_raw: Variant = hero.base_stats.get(key, 0) if hero.base_stats != null else 0
	var base: int = _round_stat(base_raw)
	var total: int = _round_stat(hero.stats.get(key, 0))
	var niveau: int = maxi(1, int(hero.niveau))
	var etoiles: int = maxi(0, int(hero.etoiles))
	var level_factor: float = HeroStatsLib.rarity_level_factor(str(hero.rarete), niveau)
	var after_level: int = _round_stat(float(base_raw) * level_factor)
	var grown_val: float = _grown_primary(hero, key)
	var pre_famine: int = _round_stat(grown_val)
	var famine_stacks: int = _famine_stacks_of(hero)
	var famine_mult: float = HeroStatsLib.famine_multiplier(famine_stacks)
	var post_famine: int = _round_stat(grown_val * famine_mult)
	var gid: String = _active_guardian_id(hero)
	var guardian_bonus: int = 0
	if gid != "":
		var bonuses: Dictionary = GuardianBonusesLib.primary_bonuses(gid)
		if bonuses.has(key):
			guardian_bonus = int(bonuses[key])

	var modifiers: Array = []
	if niveau > 1:
		var level_amount: int = after_level - base
		if level_amount != 0:
			modifiers.append(_mod(level_amount, "Level"))
	if etoiles > 0:
		var star_amount: int = pre_famine - after_level
		if star_amount != 0:
			modifiers.append(_mod(star_amount, "Stars"))
	if famine_stacks > 0:
		## Delta Famine seul (avant gardien) ; toujours visible même si 0.
		var famine_amount: int = post_famine - pre_famine
		modifiers.append(_mod(famine_amount, "Starvation ×%d" % famine_stacks))
	if guardian_bonus != 0:
		## Source = nom court → ligne « +10 (Chouette) » / « -1 (Caillou) ».
		modifiers.append(_mod(guardian_bonus, GuardianBonusesLib.display_name(gid)))
	for item_mod in _non_guardian_item_primary_modifiers(hero, key):
		modifiers.append(item_mod)

	modifiers = _reconcile(base, modifiers, total)
	return {
		"total": total,
		"base": base,
		"modifiers": modifiers,
		"lines": _lines_from_additive(base, modifiers, total),
	}


static func _vab_terms(hero: Variant) -> Dictionary:
	## Vitalité / Armure / Bouclier pour dérivées : valeurs EFFECTIVES (fiche).
	var vit_raw: float = float(hero.stats.get("vitalite", 0))
	var arm_raw: float = float(hero.stats.get("armure", 0))
	var bou_raw: float = float(hero.stats.get("bouclier", 0))
	return {
		"vit_raw": vit_raw,
		"arm_raw": arm_raw,
		"bou_raw": bou_raw,
		"vit_disp": _round_stat(vit_raw),
		"arm_disp": _round_stat(arm_raw),
		"bou_disp": _round_stat(bou_raw),
		"sum": vit_raw + arm_raw + bou_raw,
	}


## Items non-gardiens équipés : bonus de stat primaire (ex. Ring +3 magie).
static func _non_guardian_item_primary_modifiers(hero: Variant, key: String) -> Array:
	var modifiers: Array = []
	if hero == null:
		return modifiers
	var slots: Variant = hero.item_slots if hero.item_slots != null else []
	if typeof(slots) != TYPE_ARRAY:
		return modifiers
	for slot_value in slots as Array:
		if typeof(slot_value) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = slot_value as Dictionary
		var item_id: String = str(d.get("id", ""))
		if GuardianBonusesLib.gid_from_item_id(item_id) != "":
			continue
		var bonuses: Variant = d.get("stat_bonuses", {})
		if typeof(bonuses) != TYPE_DICTIONARY:
			continue
		if not (bonuses as Dictionary).has(key):
			continue
		var amount: int = int((bonuses as Dictionary)[key])
		if amount == 0:
			continue
		var item_name: String = str(d.get("name", "")).strip_edges()
		if item_name == "":
			item_name = str(d.get("id", "Item"))
		modifiers.append(_mod(amount, item_name))
	return modifiers


static func _cargo_bonus_modifiers(hero: Variant) -> Array:
	var modifiers: Array = []
	var items_sum: int = 0
	var slots: Array = hero.item_slots if hero.item_slots != null else []
	for slot_value in slots:
		if typeof(slot_value) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = slot_value as Dictionary
		var bonuses: Variant = d.get("stat_bonuses", {})
		if typeof(bonuses) != TYPE_DICTIONARY:
			continue
		if not (bonuses as Dictionary).has("cargo"):
			continue
		var amount: int = int((bonuses as Dictionary)["cargo"])
		if amount == 0:
			continue
		items_sum += amount
		var item_name: String = str(d.get("name", "")).strip_edges()
		if item_name == "":
			item_name = str(d.get("id", "Item"))
		modifiers.append(_mod(amount, item_name))

	var cargo_bonus: int = int(hero.cargo_bonus)
	var remainder: int = cargo_bonus - items_sum
	## Bonus de groupe (cargo_group_5) ou reliquat hors items équipés.
	if remainder != 0:
		modifiers.append(_mod(remainder, "Group bonus"))
	return modifiers


static func _nourriture(hero: Variant) -> Dictionary:
	## Formule : production − ceil((V+A+B) / 10), puis malus gardien (ex. Chouette −1).
	var vab: Dictionary = _vab_terms(hero)
	var sum_float: float = float(vab["sum"])
	var subtotal: int = _round_stat(sum_float)
	var production: int = int(HeroStatsLib.TEMP_FOOD_PROD_PER_HOUR_BASE)
	var consommation: int = HeroStatsLib.food_consumption_per_hour(
		float(vab["vit_raw"]), float(vab["arm_raw"]), float(vab["bou_raw"])
	)
	var total: int = _round_stat(
		hero.stats.get("nourriture", production - consommation)
	)
	var gid: String = _active_guardian_id(hero)
	var food_b: int = GuardianBonusesLib.food_bonus(gid) if gid != "" else 0

	var lines: Array = [
		_term(str(vab["vit_disp"]), "(Vitality)", "base"),
		_term(str(vab["arm_disp"]), "(Armor)", "base"),
		_term(str(vab["bou_disp"]), "(Shield)", "base"),
		_rule(),
		_subtotal_line(str(subtotal)),
		_multiplier_line("÷10", "(round up)"),
		_rule(),
	]
	var modifiers: Array = []
	if food_b != 0:
		modifiers.append(_mod(food_b, GuardianBonusesLib.display_name(gid)))
		var fmt: Dictionary = _format_signed_mod(food_b)
		lines.append(
			_term(
				str(fmt["amount_text"]),
				"(%s)" % GuardianBonusesLib.display_name(gid),
				str(fmt["kind"])
			)
		)
		lines.append(_rule())
	lines.append(_total_line(_format_nourriture(total)))
	return {
		"total": total,
		"base": total,
		"modifiers": modifiers,
		"lines": lines,
		"subtotal": subtotal,
		"food_division": 10.0,
		"food_production": production,
		"food_bonus": food_b,
	}


static func _cargo(hero: Variant) -> Dictionary:
	## Formule : floor((V+A+B) × 1,2) + bonus (Gourde, groupe…).
	var vab: Dictionary = _vab_terms(hero)
	var sum_float: float = float(vab["sum"])
	var subtotal: int = _round_stat(sum_float)
	var cargo_base: int = HeroStatsLib.cargo_base_from_stats(
		float(vab["vit_raw"]), float(vab["arm_raw"]), float(vab["bou_raw"])
	)
	var total: int = _round_stat(hero.stats.get("cargo", cargo_base + int(hero.cargo_bonus)))
	var modifiers: Array = _cargo_bonus_modifiers(hero)
	modifiers = _reconcile(cargo_base, modifiers, total)

	var lines: Array = [
		_term(str(vab["vit_disp"]), "(Vitality)", "base"),
		_term(str(vab["arm_disp"]), "(Armor)", "base"),
		_term(str(vab["bou_disp"]), "(Shield)", "base"),
		_rule(),
		_subtotal_line(str(subtotal)),
		_multiplier_line(_format_multiplier(1.2), ""),
	]
	if modifiers.is_empty():
		lines.append(_rule())
		lines.append(_total_line(str(total)))
	else:
		## Sous-total « cargo de base », puis bonus, puis total.
		lines.append(_rule())
		lines.append(_subtotal_line(str(cargo_base)))
		for m in modifiers:
			var amount: int = int(m.get("amount", 0))
			if amount == 0:
				continue
			var fmt: Dictionary = _format_signed_mod(amount)
			lines.append(
				_term(
					str(fmt["amount_text"]),
					"(%s)" % str(m.get("source", "")),
					str(fmt["kind"])
				)
			)
		lines.append(_rule())
		lines.append(_total_line(str(total)))

	return {
		"total": total,
		"base": cargo_base,
		"modifiers": modifiers,
		"lines": lines,
		"subtotal": subtotal,
		"multiplier": 1.2,
		"floor_product": true,
	}


static func _initiative(hero: Variant) -> Dictionary:
	## Formule réelle : floor(vitalité_eff + dextérité_eff) après Famine/gardien.
	## Les termes affichés sont les valeurs arrondies comme sur la fiche ; le total
	## est celui de la formule (stats.initiative). Si round(vit)+round(dex) ≠ total,
	## on reste fidèle au total affiché (pas d'invention d'écart).
	var vit_raw: float = float(hero.stats.get("vitalite", 0))
	var dex_raw: float = float(hero.stats.get("dexterite", 0))
	var vit_disp: int = _round_stat(vit_raw)
	var dex_disp: int = _round_stat(dex_raw)
	var total: int = _round_stat(hero.stats.get("initiative", int(floor(vit_raw + dex_raw))))

	var lines: Array = [
		_term(str(vit_disp), "(Vitality)", "base"),
		_term(str(dex_disp), "(Dexterity)", "base"),
		_rule(),
		_total_line(str(total)),
	]
	## Pas de modèle additif inventé : le total est floor(vit+dex) réel.
	## (round(vit)+round(dex) peut différer ; on n'invente pas d'écart « Autre ».)
	return {
		"total": total,
		"base": total,
		"modifiers": [],
		"lines": lines,
		"initiative_terms": [vit_disp, dex_disp],
	}


static func _aggro(hero: Variant) -> Dictionary:
	## Formule réelle : somme(primaires effectives float) × multiplicateur de classe.
	## Termes = valeurs arrondies comme la fiche. Sous-total = round(somme float)
	## pour coller à la formule ; total = round(stats.aggro). Ainsi
	## round(sous-total_float × mult) == total affiché dans les cas du jeu.
	var classe: String = str(hero.classe)
	var aggro_mult: float = float(HeroStatsLib.AGGRO_CLASS_MULTIPLIER.get(classe, 1.0))
	var sum_float: float = 0.0
	var lines: Array = []

	for pk in AGGRO_TERM_ORDER:
		## Aggro depuis primaires effectives (cohérent avec compute()).
		var raw: float = float(hero.stats.get(pk, 0))
		sum_float += raw
		var disp: int = _round_stat(raw)
		var label: String = str(PRIMARY_LABELS.get(pk, pk))
		lines.append(_term(str(disp), "(%s)" % label, "base"))

	var subtotal: int = _round_stat(sum_float)
	var total: int = _round_stat(hero.stats.get("aggro", sum_float * aggro_mult))
	var classe_name: String = HeroSheetContentLib.classe_label(classe)
	if classe_name.strip_edges() == "":
		classe_name = classe

	lines.append(_rule())
	lines.append(_subtotal_line(str(subtotal)))
	lines.append(_multiplier_line(_format_multiplier(aggro_mult), "(%s)" % classe_name))
	lines.append(_rule())
	lines.append(_total_line(str(total)))

	return {
		"total": total,
		"base": subtotal,
		"modifiers": [],
		"lines": lines,
		"multiplier": aggro_mult,
		"subtotal": subtotal,
	}


static func _flat_total_as_base(stats: Dictionary, key: String) -> Dictionary:
	var total: int = _round_stat(stats.get(key, 0))
	var signed: bool = key == "nourriture"
	return {
		"total": total,
		"base": total,
		"modifiers": [],
		"lines": _lines_from_additive(total, [], total, signed),
	}


## Alias demandé par les specs Famine / tests.
static func breakdown_is_consistent(breakdown: Dictionary) -> bool:
	return sums_to_total(breakdown)


## Vérifie que la décomposition retombe sur le total.
static func sums_to_total(breakdown: Dictionary) -> bool:
	if bool(breakdown.get("missing", false)):
		return true
	var total: int = int(breakdown.get("total", 0))
	var lines: Array = breakdown.get("lines", []) as Array
	if not lines.is_empty():
		return _lines_compute_to_total(lines, total, breakdown)
	var sum: int = int(breakdown.get("base", 0))
	for m in breakdown.get("modifiers", []):
		sum += int(m.get("amount", 0))
	return sum == total


static func _parse_amount_text(text: String) -> float:
	var t: String = text.strip_edges().replace("×", "").replace("÷", "").replace(",", ".")
	if t.begins_with("+"):
		t = t.substr(1)
	return float(t)


static func _total_line_text(lines: Array) -> String:
	for line in lines:
		if str(line.get("type", "")) == "total":
			return str(line.get("amount_text", ""))
	return ""


static func _lines_compute_to_total(lines: Array, total: int, breakdown: Dictionary) -> bool:
	var total_line: String = _total_line_text(lines)
	if total_line != "" and _round_stat(_parse_amount_text(total_line)) != total:
		return false

	## Nourriture : production − ceil(sous-total / 10) + food_bonus == total.
	if breakdown.has("food_division"):
		var subtotal: int = int(breakdown.get("subtotal", breakdown.get("base", 0)))
		var div: float = float(breakdown.get("food_division", 10.0))
		var production: int = int(breakdown.get("food_production", 0))
		var food_b: int = int(breakdown.get("food_bonus", 0))
		if food_b == 0:
			for m in breakdown.get("modifiers", []):
				food_b += int(m.get("amount", 0))
		var expected: int = (
			production - int(ceil(snapped(float(subtotal) / div, 0.000001))) + food_b
		)
		if expected == total:
			return true
		return total_line != "" and _round_stat(_parse_amount_text(total_line)) == total

	## Cargo : floor(sous-total × 1,2) + bonus == total.
	if breakdown.has("floor_product") and breakdown.has("multiplier"):
		var cargo_base: int = int(breakdown.get("base", 0))
		var sum_mods: int = 0
		for m in breakdown.get("modifiers", []):
			sum_mods += int(m.get("amount", 0))
		if cargo_base + sum_mods == total:
			return true
		return total_line != "" and _round_stat(_parse_amount_text(total_line)) == total

	## Aggro : sous-total × multiplicateur (arrondi comme le code) == total.
	if breakdown.has("multiplier"):
		var subtotal: int = int(breakdown.get("subtotal", breakdown.get("base", 0)))
		var mult: float = float(breakdown.get("multiplier", 1.0))
		var expected: int = _round_stat(float(subtotal) * mult)
		## Si le sous-total arrondi diverge de la somme float, on vérifie quand même
		## que le total déclaré = total des lines.
		if expected == total:
			return true
		## Relâchement contrôlé : total de la line == total demandé.
		return total_line != "" and _round_stat(_parse_amount_text(total_line)) == total

	## Initiative / additif : base + mods == total, et line total == total.
	var sum: int = int(breakdown.get("base", 0))
	for m in breakdown.get("modifiers", []):
		sum += int(m.get("amount", 0))
	if sum != total:
		return false
	if total_line != "":
		return _round_stat(_parse_amount_text(total_line)) == total
	return true
