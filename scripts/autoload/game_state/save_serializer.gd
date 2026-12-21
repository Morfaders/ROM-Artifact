extends RefCounted

## Sérialisation de campagne (clés JSON, valeurs par défaut, sanitize items).
## Aucune référence à l'autoload GameState : l'état est passé en paramètre.

const HeroPersonalitiesLib := preload("res://scripts/stats/hero_personalities.gd")


static func is_int_like(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


static func serialize_used_card_ids(state: Node) -> Array:
	## Liste par groupe : [[card_id, ...], ...]
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var ids: Array = []
		for card_id in group.used_card_ids.keys():
			if bool(group.used_card_ids.get(card_id, false)):
				ids.append(str(card_id))
		out.append(ids)
	return out


static func serialize_food_stock(state: Node) -> Array:
	## Liste par groupe : [stock_g0, stock_g1, ...]
	var out: Array = []
	for entry in state.player_groups:
		out.append(int(entry.food_stock))
	return out


static func serialize_bonus_action_used(state: Node) -> Array:
	## Liste par groupe : [[used_h0, used_h1, ...], ...] en 0/1.
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var row: Array = []
		for hero_entry in group.heroes:
			row.append(1 if hero_entry.bonus_action_used_this_turn else 0)
		out.append(row)
	return out


static func serialize_famine_stacks(state: Node) -> Array:
	## Liste par groupe : [[stacks_h0, stacks_h1, ...], ...]
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var row: Array = []
		for hero_entry in group.heroes:
			row.append(int(hero_entry.famine_stacks))
		out.append(row)
	return out


static func serialize_hero_traits(state: Node) -> Array:
	var rows: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var group_row: Array = []
		for hero_entry in group.heroes:
			var hero: Variant = hero_entry
			group_row.append(
				{
					"permanent_traits": hero.get_permanent_traits().duplicate(true),
					"temporary_traits": hero.get_temporary_traits().duplicate(true),
				}
			)
		rows.append(group_row)
	return rows


static func serialize_hero_hp(state: Node) -> Array:
	## Liste par groupe : [[hp_h0, hp_h1, ...], ...]
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var row: Array = []
		for hero_entry in group.heroes:
			row.append(int(hero_entry.hp))
		out.append(row)
	return out


static func serialize_cargo_bonus(state: Node) -> Array:
	## Liste par groupe : [[bonus_h0, bonus_h1, ...], ...]
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var row: Array = []
		for hero_entry in group.heroes:
			row.append(int(hero_entry.cargo_bonus))
		out.append(row)
	return out


static func serialize_personnalites(state: Node) -> Array:
	## Liste par groupe : [[id_h0, id_h1, ...], ...]
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var row: Array = []
		for hero_entry in group.heroes:
			row.append(HeroPersonalitiesLib.normalize(str(hero_entry.personnalite)))
		out.append(row)
	return out


static func serialize_item_slots(state: Node) -> Array:
	## Liste par groupe : [[[slot0, slot1, slot2], ...héros], ...groupes]
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		var group_row: Array = []
		for hero_entry in group.heroes:
			var hero: Variant = hero_entry
			var slots: Array = []
			for i in range(state.ITEM_SLOT_COUNT):
				var value: Variant = hero.item_slots[i] if i < hero.item_slots.size() else ""
				if typeof(value) == TYPE_DICTIONARY:
					slots.append(sanitize_item_dict(value as Dictionary))
				elif typeof(value) == TYPE_STRING and str(value) != "":
					slots.append(str(value))
				else:
					slots.append("")
			group_row.append(slots)
		out.append(group_row)
	return out


static func sanitize_item_dict(d: Dictionary) -> Dictionary:
	var bonuses_raw: Variant = d.get("stat_bonuses", {})
	var bonuses: Dictionary = {}
	if typeof(bonuses_raw) == TYPE_DICTIONARY:
		for key in (bonuses_raw as Dictionary).keys():
			bonuses[str(key)] = int((bonuses_raw as Dictionary)[key])
	return {
		"id": str(d.get("id", "")),
		"name": str(d.get("name", "")),
		"icon_path": str(d.get("icon_path", "")),
		"effect_text": str(d.get("effect_text", "")),
		"lifetime": str(d.get("lifetime", "persistent")),
		"stat_bonuses": bonuses,
	}


static func serialize_coordinate(coord: Variant) -> Dictionary:
	if coord == null:
		return {"region_id": "", "x": 0, "y": 0}
	return {"region_id": str(coord.region_id), "x": int(coord.x), "y": int(coord.y)}


static func parse_bool_field(raw: Variant, default_value: bool = false) -> bool:
	if typeof(raw) == TYPE_BOOL:
		return bool(raw)
	if is_int_like(raw):
		return int(raw) != 0
	return default_value


static func parse_int_field(raw: Variant, default_value: int) -> int:
	if is_int_like(raw):
		return int(raw)
	return default_value


static func serialize_relations(relations: Array) -> Array:
	var out: Array = []
	if relations == null:
		return out
	for entry in relations:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = entry as Dictionary
		var value: Variant = d.get("value", null)
		var parsed_value: Variant = null
		if value != null and is_int_like(value):
			parsed_value = clampi(int(value), -100, 100)
		out.append({"nom": str(d.get("nom", "")), "value": parsed_value})
	return out


static func serialize_stats_dict(source: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if source == null:
		return out
	for key in source.keys():
		out[str(key)] = source[key]
	return out


static func serialize_hero_item_slots(state: Node, hero: Variant) -> Array:
	var slots: Array = []
	if hero == null:
		for _i in range(state.ITEM_SLOT_COUNT):
			slots.append("")
		return slots
	for i in range(state.ITEM_SLOT_COUNT):
		var value: Variant = hero.item_slots[i] if i < hero.item_slots.size() else ""
		if typeof(value) == TYPE_DICTIONARY:
			slots.append(sanitize_item_dict(value as Dictionary))
		elif typeof(value) == TYPE_STRING and str(value) != "":
			slots.append(str(value))
		else:
			slots.append("")
	return slots


static func serialize_bool_dict(source: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if source == null:
		return out
	for key in source.keys():
		var id_str: String = str(key)
		if id_str == "":
			continue
		if parse_bool_field(source[key], false):
			out[id_str] = true
	return out


static func serialize_hero(state: Node, hero: Variant) -> Dictionary:
	return {
		"id": str(hero.id),
		"name": str(hero.name),
		"coordinate": serialize_coordinate(hero.coordinate),
		"portrait_path": str(hero.portrait_path),
		"hp": int(hero.hp),
		"max_hp": int(hero.max_hp),
		"stamina": int(hero.stamina),
		"max_stamina": int(hero.max_stamina),
		"item_slots": serialize_hero_item_slots(state, hero),
		"classe": str(hero.classe),
		"race": str(hero.race),
		"niveau": int(hero.niveau),
		"rarete": str(hero.rarete),
		"etoiles": int(hero.etoiles),
		"base_stats": serialize_stats_dict(hero.base_stats),
		"stats": serialize_stats_dict(hero.stats),
		"croyance": hero.croyance,
		"relations": serialize_relations(hero.relations),
		"gold": int(hero.gold),
		"gems": int(hero.gems),
		"artifacts": int(hero.artifacts),
		"permanent_traits": hero.get_permanent_traits().duplicate(true),
		"temporary_traits": hero.get_temporary_traits().duplicate(true),
		"cargo_bonus": int(hero.cargo_bonus),
		"famine_stacks": int(hero.famine_stacks),
		"personnalite": HeroPersonalitiesLib.normalize(str(hero.personnalite)),
		"bonus_action_used_this_turn": bool(hero.bonus_action_used_this_turn),
		"affilie": bool(hero.affilie),
	}


static func serialize_player_group(state: Node, group: Variant) -> Dictionary:
	var heroes_data: Array = []
	for hero_entry in group.heroes:
		var hero: Variant = hero_entry
		if hero != null:
			heroes_data.append(serialize_hero(state, hero))
	return {
		"id": str(group.id),
		"name": str(group.name),
		"coordinate": serialize_coordinate(group.coordinate),
		"is_moving": bool(group.is_moving),
		"in_combat": bool(group.in_combat),
		"group_action_used_this_turn": bool(group.group_action_used_this_turn),
		"bonus_used_this_turn": serialize_bool_dict(group.bonus_used_this_turn),
		"consumed_group_action_id": str(group.consumed_group_action_id),
		"used_card_ids": serialize_bool_dict(group.used_card_ids),
		"food_stock": int(group.food_stock),
		"heroes": heroes_data,
	}


static func serialize_player_groups(state: Node) -> Array:
	var out: Array = []
	for entry in state.player_groups:
		var group: Variant = entry
		if group != null:
			out.append(serialize_player_group(state, group))
	return out
