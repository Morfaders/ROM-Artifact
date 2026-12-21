extends RefCounted

## Parsing, application et restauration de sauvegarde.
## Aucune référence à l'autoload GameState : l'état est passé en paramètre.

const HeroStatsLib := preload("res://scripts/stats/hero_stats.gd")
const HeroPersonalitiesLib := preload("res://scripts/stats/hero_personalities.gd")
const SaveSerializer := preload("res://scripts/autoload/game_state/save_serializer.gd")


## Absent / invalide → null (aucun usage mémorisé à l'apply).
static func parse_used_card_ids(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_ARRAY:
		return null
	var out: Array = []
	for row in raw as Array:
		if typeof(row) != TYPE_ARRAY:
			return null
		var ids: Array = []
		for entry in row as Array:
			ids.append(str(entry))
		out.append(ids)
	return out


static func apply_used_card_ids(state: Node, raw: Variant) -> void:
	## Array d'arrays d'ids (éventuellement déjà parsé) ; absent / invalide → rien mémorisé.
	var parsed: Variant = raw
	if typeof(raw) != TYPE_ARRAY:
		parsed = parse_used_card_ids(raw)
	if typeof(parsed) != TYPE_ARRAY:
		for entry in state.player_groups:
			entry.used_card_ids = {}
		return
	var values: Array = parsed as Array
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		group.used_card_ids = {}
		if g_i >= values.size():
			continue
		var row: Variant = values[g_i]
		if typeof(row) != TYPE_ARRAY:
			continue
		for card_id in row as Array:
			var id_str: String = str(card_id)
			if id_str != "":
				group.used_card_ids[id_str] = true


## Absent / invalide → null (fallback cargo max à l'apply).
static func parse_food_stock(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_ARRAY:
		return null
	var out: Array = []
	for value in raw as Array:
		if not SaveSerializer.is_int_like(value):
			return null
		out.append(int(value))
	return out


static func apply_food_stock(state: Node, raw: Variant) -> void:
	## Array d'ints (éventuellement déjà parsé), sinon null / invalide → fallback cargo.
	var parsed: Variant = parse_food_stock(raw)
	var use_saved: bool = typeof(parsed) == TYPE_ARRAY
	var values: Array = parsed as Array if use_saved else []
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var cargo_max: int = state.group_food_cargo_max(group)
		if use_saved and g_i < values.size():
			group.food_stock = int(values[g_i])
		else:
			group.food_stock = cargo_max
		state.clamp_group_food(group)


## Absent / invalide → [] (tous disponibles) ; valeurs non 0 → consommée.
static func parse_bonus_action_used(raw: Variant) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for group_v in raw as Array:
		if typeof(group_v) != TYPE_ARRAY:
			return []
		var row: Array = []
		for value in group_v as Array:
			if typeof(value) == TYPE_BOOL:
				row.append(1 if bool(value) else 0)
			elif SaveSerializer.is_int_like(value):
				row.append(1 if int(value) != 0 else 0)
			else:
				return []
		out.append(row)
	return out


static func apply_bonus_action_used(state: Node, raw: Variant) -> void:
	var rows: Array = parse_bonus_action_used(raw)
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var row: Array = []
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_ARRAY:
			row = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			var used: bool = false
			if h_i < row.size() and SaveSerializer.is_int_like(row[h_i]):
				used = int(row[h_i]) != 0
			group.heroes[h_i].bonus_action_used_this_turn = used


static func apply_hero_traits(state: Node, raw: Variant) -> void:
	if typeof(raw) != TYPE_ARRAY:
		return
	var rows: Array = raw as Array
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var group_row: Array = []
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_ARRAY:
			group_row = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			if h_i >= group_row.size() or typeof(group_row[h_i]) != TYPE_DICTIONARY:
				continue
			group.heroes[h_i].apply_traits_from_save(group_row[h_i] as Dictionary)


## Absent / invalide → ne change rien (PV tels que recréés après recompute).
## Valeur non entière : ignore ce héros ; hors bornes → clamp 0…max_hp.
static func apply_hero_hp(state: Node, raw: Variant) -> void:
	if typeof(raw) != TYPE_ARRAY:
		return
	var rows: Array = raw as Array
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		if g_i >= rows.size() or typeof(rows[g_i]) != TYPE_ARRAY:
			continue
		var row: Array = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			if h_i >= row.size() or not SaveSerializer.is_int_like(row[h_i]):
				continue
			var hero: Variant = group.heroes[h_i]
			hero.hp = clampi(int(row[h_i]), 0, hero.max_hp)


## Absent / invalide / mal typé → [] (tous à 0), sans rejeter la sauvegarde.
static func parse_famine_stacks(raw: Variant) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for group_v in raw as Array:
		if typeof(group_v) != TYPE_ARRAY:
			return []
		var row: Array = []
		for value in group_v as Array:
			if not SaveSerializer.is_int_like(value):
				return []
			row.append(HeroStatsLib.clamp_famine_stacks(int(value)))
		out.append(row)
	return out


static func apply_famine_stacks(state: Node, bonuses: Variant) -> void:
	## Absent / invalide → tous à 0 ; hors bornes → clamp 0…10 ; puis recompute.
	var rows: Array = parse_famine_stacks(bonuses)
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var row: Array = []
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_ARRAY:
			row = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			var hero: Variant = group.heroes[h_i]
			var stacks: int = 0
			if h_i < row.size() and SaveSerializer.is_int_like(row[h_i]):
				stacks = HeroStatsLib.clamp_famine_stacks(int(row[h_i]))
			hero.set_famine_stacks(stacks)
			hero.recompute_stats()


## Absent / invalide / mal typé → [] (tous à 0), sans rejeter la sauvegarde.
static func parse_cargo_bonus(raw: Variant) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for group_v in raw as Array:
		if typeof(group_v) != TYPE_ARRAY:
			return []
		var row: Array = []
		for value in group_v as Array:
			if not SaveSerializer.is_int_like(value):
				return []
			row.append(int(value))
		out.append(row)
	return out


static func apply_cargo_bonus(state: Node, bonuses: Variant) -> void:
	var rows: Array = bonuses as Array if typeof(bonuses) == TYPE_ARRAY else []
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var row: Array = []
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_ARRAY:
			row = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			var hero: Variant = group.heroes[h_i]
			var bonus: int = 0
			if h_i < row.size() and SaveSerializer.is_int_like(row[h_i]):
				bonus = int(row[h_i])
			hero.cargo_bonus = bonus
			hero.recompute_stats()


## Absent / invalide / mal typé → [] (tous pacifiste), sans rejeter la sauvegarde.
static func parse_personnalites(raw: Variant) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for group_v in raw as Array:
		if typeof(group_v) != TYPE_ARRAY:
			return []
		var row: Array = []
		for value in group_v as Array:
			if typeof(value) != TYPE_STRING:
				return []
			row.append(HeroPersonalitiesLib.normalize(str(value)))
		out.append(row)
	return out


static func apply_personnalites(state: Node, values: Variant) -> void:
	var rows: Array = values as Array if typeof(values) == TYPE_ARRAY else []
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var row: Array = []
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_ARRAY:
			row = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			var hero: Variant = group.heroes[h_i]
			var pid: String = HeroPersonalitiesLib.DEFAULT_ID
			if h_i < row.size():
				pid = HeroPersonalitiesLib.normalize(str(row[h_i]))
			hero.personnalite = pid


## Absent / invalide / mal typé → [] (slots vides), sans rejeter la sauvegarde.
static func parse_item_slots(state: Node, raw: Variant) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for group_v in raw as Array:
		if typeof(group_v) != TYPE_ARRAY:
			return []
		var group_row: Array = []
		for hero_v in group_v as Array:
			if typeof(hero_v) != TYPE_ARRAY:
				return []
			var slots: Array = []
			var hero_arr: Array = hero_v as Array
			for i in range(state.ITEM_SLOT_COUNT):
				if i >= hero_arr.size():
					slots.append("")
					continue
				var value: Variant = hero_arr[i]
				if typeof(value) == TYPE_DICTIONARY:
					var parsed_item: Variant = parse_item_slot_value(value)
					if parsed_item == null:
						return []
					## Legacy : Repas était stocké en item ; désormais consommable → slot vide.
					if (
						typeof(parsed_item) == TYPE_DICTIONARY
						and str((parsed_item as Dictionary).get("id", "")) == "repas"
					):
						slots.append("")
					else:
						slots.append(parsed_item)
				elif typeof(value) == TYPE_STRING:
					slots.append(str(value))
				elif value == null:
					slots.append("")
				else:
					return []
			group_row.append(slots)
		out.append(group_row)
	return out


static func parse_item_slot_value(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = value as Dictionary
	## Validation stricte des clés attendues.
	for required in ["id", "name", "icon_path", "effect_text", "lifetime", "stat_bonuses"]:
		if not d.has(required):
			return null
	if typeof(d["stat_bonuses"]) != TYPE_DICTIONARY:
		return null
	var bonuses: Dictionary = {}
	for key in (d["stat_bonuses"] as Dictionary).keys():
		var amount: Variant = (d["stat_bonuses"] as Dictionary)[key]
		if not SaveSerializer.is_int_like(amount):
			return null
		bonuses[str(key)] = int(amount)
	return {
		"id": str(d["id"]),
		"name": str(d["name"]),
		"icon_path": str(d["icon_path"]),
		"effect_text": str(d["effect_text"]),
		"lifetime": str(d["lifetime"]),
		"stat_bonuses": bonuses,
	}


static func apply_item_slots(state: Node, slots_data: Variant) -> void:
	var rows: Array = slots_data as Array if typeof(slots_data) == TYPE_ARRAY else []
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		var group_row: Array = []
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_ARRAY:
			group_row = rows[g_i] as Array
		for h_i in range(group.heroes.size()):
			var hero: Variant = group.heroes[h_i]
			var source: Array = []
			if h_i < group_row.size() and typeof(group_row[h_i]) == TYPE_ARRAY:
				source = group_row[h_i] as Array
			hero.item_slots = state.get_script().Hero._normalize_item_slots(source)


static func parse_coordinate(state: Node, raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return state.get_script().Coordinate.new(
			state.TEMP_START_REGION_ID, state.TEMP_START_X, state.TEMP_START_Y
		)
	var d: Dictionary = raw as Dictionary
	var region_id: String = str(d.get("region_id", state.TEMP_START_REGION_ID))
	var x: int = state.TEMP_START_X
	var y: int = state.TEMP_START_Y
	if SaveSerializer.is_int_like(d.get("x", null)):
		x = int(d.get("x"))
	if SaveSerializer.is_int_like(d.get("y", null)):
		y = int(d.get("y"))
	return state.get_script().Coordinate.new(region_id, x, y)


static func parse_relations(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry in raw as Array:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry as Dictionary
		var value: Variant = d.get("value", null)
		var parsed_value: Variant = null
		if value != null and SaveSerializer.is_int_like(value):
			parsed_value = clampi(int(value), -100, 100)
		out.append({"nom": str(d.get("nom", "")), "value": parsed_value})
	return out


static func parse_croyance(raw: Variant) -> Variant:
	## Absent / null / invalide → null ; sinon clamp −100…100.
	if raw == null:
		return null
	if not SaveSerializer.is_int_like(raw):
		return null
	return clampi(int(raw), -100, 100)


static func parse_stats_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw as Dictionary
	for key in d.keys():
		out[str(key)] = d[key]
	return out


static func parse_hero_item_slots(state: Node, raw: Variant) -> Array:
	var source: Array = []
	if typeof(raw) == TYPE_ARRAY:
		var hero_arr: Array = raw as Array
		for i in range(state.ITEM_SLOT_COUNT):
			if i >= hero_arr.size():
				source.append("")
				continue
			var value: Variant = hero_arr[i]
			if typeof(value) == TYPE_DICTIONARY:
				var parsed_item: Variant = parse_item_slot_value(value)
				if parsed_item == null:
					source.append("")
				elif (
					typeof(parsed_item) == TYPE_DICTIONARY
					and str((parsed_item as Dictionary).get("id", "")) == "repas"
				):
					source.append("")
				else:
					source.append(parsed_item)
			elif typeof(value) == TYPE_STRING:
				source.append(str(value))
			else:
				source.append("")
	return state.get_script().Hero._normalize_item_slots(source)


static func parse_bool_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw as Dictionary
		for key in d.keys():
			var id_str: String = str(key)
			if id_str != "" and SaveSerializer.parse_bool_field(d[key], false):
				out[id_str] = true
		return out
	if typeof(raw) == TYPE_ARRAY:
		for entry in raw as Array:
			var id_str: String = str(entry)
			if id_str != "":
				out[id_str] = true
	return out


static func parse_hero(state: Node, raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = raw as Dictionary
	var hero_id: String = str(d.get("id", "")).strip_edges()
	if hero_id == "":
		return null
	var max_hp: int = maxi(1, SaveSerializer.parse_int_field(d.get("max_hp", 100), 100))
	var max_stamina: int = maxi(1, SaveSerializer.parse_int_field(d.get("max_stamina", 100), 100))
	var hero: Variant = state.get_script().Hero.new(
		hero_id,
		str(d.get("name", hero_id)),
		parse_coordinate(state, d.get("coordinate", null)),
		str(d.get("portrait_path", "")),
		SaveSerializer.parse_int_field(d.get("hp", max_hp), max_hp),
		max_hp,
		SaveSerializer.parse_int_field(d.get("stamina", 100), 100),
		max_stamina,
		parse_hero_item_slots(state, d.get("item_slots", []))
	)
	hero.classe = str(d.get("classe", ""))
	hero.race = str(d.get("race", "humain"))
	if hero.race == "":
		hero.race = "humain"
	hero.niveau = maxi(1, SaveSerializer.parse_int_field(d.get("niveau", 1), 1))
	hero.rarete = str(d.get("rarete", "gris"))
	if hero.rarete == "":
		hero.rarete = "gris"
	hero.etoiles = maxi(0, SaveSerializer.parse_int_field(d.get("etoiles", 0), 0))
	hero.base_stats = parse_stats_dict(d.get("base_stats", {}))
	hero.stats = parse_stats_dict(d.get("stats", {}))
	hero.croyance = parse_croyance(d.get("croyance", null) if d.has("croyance") else null)
	hero.relations = parse_relations(d.get("relations", []))
	hero.gold = SaveSerializer.parse_int_field(d.get("gold", 0), 0)
	hero.gems = SaveSerializer.parse_int_field(d.get("gems", 0), 0)
	hero.artifacts = SaveSerializer.parse_int_field(d.get("artifacts", 0), 0)
	hero.apply_traits_from_save(
		{
			"permanent_traits": d.get("permanent_traits", []),
			"temporary_traits": d.get("temporary_traits", []),
		}
	)
	hero.cargo_bonus = SaveSerializer.parse_int_field(d.get("cargo_bonus", 0), 0)
	hero.set_famine_stacks(SaveSerializer.parse_int_field(d.get("famine_stacks", 0), 0))
	hero.personnalite = HeroPersonalitiesLib.normalize(
		str(d.get("personnalite", HeroPersonalitiesLib.DEFAULT_ID))
	)
	hero.bonus_action_used_this_turn = SaveSerializer.parse_bool_field(
		d.get("bonus_action_used_this_turn", false), false
	)
	hero.affilie = SaveSerializer.parse_bool_field(d.get("affilie", false), false)
	hero.hp = clampi(hero.hp, 0, hero.max_hp)
	hero.stamina = clampi(hero.stamina, 0, hero.max_stamina)
	return hero


static func parse_player_group(state: Node, raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = raw as Dictionary
	var group_id: String = str(d.get("id", "")).strip_edges()
	if group_id == "":
		return null
	var group: Variant = state.get_script().PlayerGroup.new(
		group_id,
		str(d.get("name", group_id)),
		parse_coordinate(state, d.get("coordinate", null))
	)
	group.is_moving = SaveSerializer.parse_bool_field(d.get("is_moving", false), false)
	group.in_combat = SaveSerializer.parse_bool_field(d.get("in_combat", false), false)
	group.group_action_used_this_turn = SaveSerializer.parse_bool_field(
		d.get("group_action_used_this_turn", false), false
	)
	group.bonus_used_this_turn = parse_bool_dict(d.get("bonus_used_this_turn", {}))
	group.consumed_group_action_id = str(d.get("consumed_group_action_id", ""))
	group.used_card_ids = parse_bool_dict(d.get("used_card_ids", {}))
	group.food_stock = SaveSerializer.parse_int_field(d.get("food_stock", 0), 0)
	var heroes_raw: Variant = d.get("heroes", [])
	if typeof(heroes_raw) == TYPE_ARRAY:
		for hero_raw in heroes_raw as Array:
			var parsed_hero: Variant = parse_hero(state, hero_raw)
			if parsed_hero != null:
				group.heroes.append(parsed_hero)
	return group


## Absent / mal typé / vide → null (chemin legacy). Groupes vides autorisés
## (tous les héros d'un groupe peuvent être morts).
static func parse_player_groups(state: Node, raw: Variant) -> Variant:
	if typeof(raw) != TYPE_ARRAY:
		return null
	var parsed_groups: Array = []
	for entry in raw as Array:
		var parsed_group: Variant = parse_player_group(state, entry)
		if parsed_group == null:
			continue
		var group: Variant = parsed_group
		parsed_groups.append(SaveSerializer.serialize_player_group(state, group))
	if parsed_groups.is_empty():
		return null
	return parsed_groups


static func parse_active_group_index(raw: Variant) -> int:
	if SaveSerializer.is_int_like(raw):
		return int(raw)
	return 0


static func try_restore_player_groups(state: Node, save_data: Dictionary) -> bool:
	var parsed: Variant = save_data.get("player_groups", null)
	if typeof(parsed) != TYPE_ARRAY:
		return false
	var rows: Array = parsed as Array
	if rows.is_empty():
		return false
	var restored: Array = []
	for entry in rows:
		var parsed_group: Variant = parse_player_group(state, entry)
		if parsed_group == null:
			continue
		var group: Variant = parsed_group
		restored.append(group)
	if restored.is_empty():
		return false
	state.player_groups = restored
	var idx: int = parse_active_group_index(save_data.get("active_group_index", 0))
	state.active_group_index = clampi(idx, 0, state.player_groups.size() - 1)
	state._sync_group_seq_from_groups()
	state._sync_player_hero_from_groups()
	return true


static func reapply_saved_group_runtime(state: Node, raw_groups: Variant) -> void:
	if typeof(raw_groups) != TYPE_ARRAY:
		return
	var rows: Array = raw_groups as Array
	for g_i in range(state.player_groups.size()):
		var group: Variant = state.player_groups[g_i]
		if group == null:
			continue
		var group_data: Dictionary = {}
		if g_i < rows.size() and typeof(rows[g_i]) == TYPE_DICTIONARY:
			group_data = rows[g_i] as Dictionary
		var heroes_raw: Array = []
		if typeof(group_data.get("heroes", [])) == TYPE_ARRAY:
			heroes_raw = group_data.get("heroes", []) as Array
		for h_i in range(group.heroes.size()):
			var hero: Variant = group.heroes[h_i]
			if hero == null:
				continue
			var hero_data: Dictionary = {}
			if h_i < heroes_raw.size() and typeof(heroes_raw[h_i]) == TYPE_DICTIONARY:
				hero_data = heroes_raw[h_i] as Dictionary
			if SaveSerializer.is_int_like(hero_data.get("max_stamina", null)):
				hero.max_stamina = maxi(1, int(hero_data.get("max_stamina")))
			if SaveSerializer.is_int_like(hero_data.get("stamina", null)):
				hero.stamina = int(hero_data.get("stamina"))
			hero.stamina = clampi(hero.stamina, 0, hero.max_stamina)
			if SaveSerializer.is_int_like(hero_data.get("hp", null)):
				hero.hp = clampi(int(hero_data.get("hp")), 0, hero.max_hp)
			else:
				hero.hp = clampi(hero.hp, 0, hero.max_hp)
			hero.apply_traits_from_save(
				{
					"permanent_traits": hero_data.get("permanent_traits", hero.permanent_traits),
					"temporary_traits": hero_data.get("temporary_traits", hero.temporary_traits),
				}
			)
		if SaveSerializer.is_int_like(group_data.get("food_stock", null)):
			group.food_stock = int(group_data.get("food_stock"))
		else:
			group.food_stock = state.group_food_cargo_max(group)
		state.clamp_group_food(group)


static func read_save_data(state: Node) -> Variant:
	if not FileAccess.file_exists(state.save_path):
		return null
	var file := FileAccess.open(state.save_path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	var data: Dictionary = parsed as Dictionary
	if not data.has("version") or not data.has("step") or not data.has("docks_theme"):
		return null
	if not SaveSerializer.is_int_like(data["version"]) or int(data["version"]) != state.SAVE_VERSION:
		return null
	if not SaveSerializer.is_int_like(data["step"]) or not SaveSerializer.is_int_like(data["docks_theme"]):
		return null
	var step_value: int = int(data["step"])
	## Accepte DOCKS (3) et SOUTERRAINS (4) ; une ancienne sauvegarde step=3 reste les Docks.
	if step_value < int(state.Step.CHURCH) or step_value > int(state.Step.SOUTERRAINS):
		return null
	return {
		"version": state.SAVE_VERSION,
		"step": step_value,
		"docks_theme": int(data["docks_theme"]),
		"cargo_bonus": parse_cargo_bonus(data.get("cargo_bonus", null)),
		"food_stock": parse_food_stock(data.get("food_stock", null)),
		"item_slots": parse_item_slots(state, data.get("item_slots", null)),
		"personnalites": parse_personnalites(data.get("personnalites", null)),
		"famine_stacks": parse_famine_stacks(data.get("famine_stacks", null)),
		## Brut : _apply_hero_hp ignore absent/invalide (pas de rejet de sauvegarde).
		"hero_hp": data.get("hero_hp", null),
		"hero_traits": data.get("hero_traits", null),
		"bonus_action_used_this_turn": parse_bonus_action_used(
			data.get("bonus_action_used_this_turn", null)
		),
		"guardian_id": state._parse_guardian_id(data.get("guardian_id", "")),
		"used_card_ids": parse_used_card_ids(data.get("used_card_ids", null)),
		"granted_action_card_ids": state._parse_granted_action_card_ids(
			data.get("granted_action_card_ids", [])
		),
		"scheduled_combat": state._parse_scheduled_combat(data.get("scheduled_combat", {})),
		"combat_ended_at_current_location": bool(
			data.get("combat_ended_at_current_location", false)
		),
		"stairway_combat_fled": bool(data.get("stairway_combat_fled", false)),
		"stairway_turn_passed": bool(data.get("stairway_turn_passed", false)),
		"stairway_wall_dilemma_pending": bool(data.get("stairway_wall_dilemma_pending", false)),
		"stairway_wall_dilemma_resolved": bool(data.get("stairway_wall_dilemma_resolved", false)),
		"stairway_shiny_gold_claimed": bool(data.get("stairway_shiny_gold_claimed", false)),
		"souterrains_night_active": bool(data.get("souterrains_night_active", false)),
		"night_watch_hero_id": str(data.get("night_watch_hero_id", "")),
		"vampire_watch_choice": str(data.get("vampire_watch_choice", "")),
		"event_souterrains_theft": bool(data.get("event_souterrains_theft", false)),
		"event_prince_dreamed": bool(data.get("event_prince_dreamed", false)),
		"event_nat_search": str(data.get("event_nat_search", "")),
		"church_allies_recruited": bool(data.get("church_allies_recruited", false)),
		"church_end_cinematic_played": (
			bool(data.get("church_end_cinematic_played", false))
			if data.has("church_end_cinematic_played")
			else step_value != int(state.Step.CHURCH)
		),
		"nat_relation": state._clamp_nat_relation(data.get("nat_relation", 0)),
		"water_chamber_wizard_arrived": bool(data.get("water_chamber_wizard_arrived", false)),
		"turn": (
			int(data["turn"])
			if data.has("turn") and SaveSerializer.is_int_like(data["turn"]) and int(data["turn"]) >= 1
			else 1
		),
		## Absent / mal typé / vide → null : load_campaign retombe sur le chemin legacy.
		"player_groups": parse_player_groups(state, data.get("player_groups", null)),
		"active_group_index": parse_active_group_index(data.get("active_group_index", 0)),
	}
