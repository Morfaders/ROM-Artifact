extends SceneTree

## Récompenses Escalier : victoire C00020 (+15 or + Ring), bonus magie, +10 or mur intact.

const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const StatBreakdownLib := preload("res://scripts/ui/stat_breakdown.gd")

const TEST_SAVE := "user://test_recompenses_squelette.json"
const REAL_SAVE := "user://save.json"
const RING_ID := "skeleton_ring"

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

	_check_victory_gold_and_ring()
	_check_ring_bonus_carrier_detach_and_save()
	_check_wall_holds_nat_free_plus_10_once()
	_check_nat_blocked_zero_gold()
	_check_flee_or_defeat_no_rewards()

	_cleanup()
	_finish()


func _cleanup() -> void:
	if _gs != null:
		_gs.set("save_path", _saved_path if _saved_path != "" else REAL_SAVE)
		_gs.set("stairway_wall_break_force", -1)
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


func _leader() -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null or group.heroes.is_empty():
		return null
	return group.heroes[0]


func _leader_gold() -> int:
	var leader: Variant = _leader()
	if leader == null:
		return -1
	return int(leader.gold)


func _dilemma_card(card_id: String) -> Variant:
	for c in LocationDecks.make_stairway_dilemma_cards():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _voyage_card() -> Variant:
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null and str(c.id) == "voyage":
			return c
	return null


func _niches_card() -> Variant:
	for c in LocationDecks.build_hand(_gs.Step.STAIRWAY):
		if c != null and str(c.id) == "fouille_niches":
			return c
	return null


func _prep_stairway() -> void:
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.set("stairway_wall_break_force", 0)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _buff_heroes_for_victory() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		hero_entry.hp = int(hero_entry.max_hp)
		if hero_entry.stats is Dictionary:
			hero_entry.stats["force"] = 400.0
			hero_entry.stats["initiative"] = 300.0
			hero_entry.stats["dexterite"] = 80.0


func _kill_heroes() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry != null:
			hero_entry.hp = 0


func _find_ring_on_group() -> Dictionary:
	var group: Variant = _gs.call("get_active_group")
	var out := {"hero": null, "slot": -1, "item": {}}
	if group == null:
		return out
	for hero_entry in group.heroes:
		var hero: Variant = hero_entry
		if hero == null:
			continue
		for i in range(hero.item_slots.size()):
			var value: Variant = hero.item_slots[i]
			if typeof(value) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = value as Dictionary
			if str(d.get("id", "")) == RING_ID:
				out["hero"] = hero
				out["slot"] = i
				out["item"] = d
				return out
	return out


func _group_has_ring() -> bool:
	return _find_ring_on_group().get("hero") != null


func _trigger_dilemma() -> bool:
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	return bool(_gs.call("has_pending_dilemma"))


func _leave_stairway_by_voyage() -> bool:
	var voyage: Variant = _voyage_card()
	if voyage == null:
		return false
	var sel: Dictionary = _gs.call("select_pending_group_action", voyage) as Dictionary
	if not bool(sel.get("ok", false)):
		return false
	_gs.call("resolve_turn")
	return int(_gs.get("current_step")) != int(_gs.Step.STAIRWAY)


func _check_victory_gold_and_ring() -> void:
	_prep_stairway()
	var gold_before: int = _leader_gold()
	if not _trigger_dilemma():
		_fail("victoire C00020 : dilemme non déclenché")
		return
	_buff_heroes_for_victory()
	var combat: Variant = _dilemma_card("C00020")
	if combat == null:
		_fail("victoire C00020 : carte absente")
		return
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	var combat_result: Dictionary = resolved.get("combat_result", {}) as Dictionary
	var reason: String = str(combat_result.get("end_reason", ""))
	var gold_after: int = _leader_gold()
	var ring: Dictionary = _find_ring_on_group()
	var item: Dictionary = ring.get("item", {}) as Dictionary
	var magie_bonus: int = 0
	if typeof(item.get("stat_bonuses", {})) == TYPE_DICTIONARY:
		magie_bonus = int((item.get("stat_bonuses", {}) as Dictionary).get("magie", 0))
	var rewards: Array = combat_result.get("rewards", []) as Array
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var last_rewards: Array = last.get("rewards", []) as Array
	var has_gold := false
	var has_ring := false
	var gold_recipients_ok := false
	var ring_recipient_ok := false
	var ring_icon_ok := false
	var gold_icon_ok := false
	var leader: Variant = _leader()
	var leader_id: String = str(leader.id) if leader != null else ""
	for entry_v in rewards:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_v as Dictionary
		if str(entry.get("type", "")) == "gold" and int(entry.get("amount", 0)) == 15:
			has_gold = true
			gold_icon_ok = str(entry.get("icon_path", "")) == "res://assets/icons/currencies/or.png"
			var gold_ids: Array = entry.get("recipient_ids", []) as Array
			for gid in gold_ids:
				if str(gid) == leader_id:
					gold_recipients_ok = true
		if str(entry.get("type", "")) == "item" and str(entry.get("id", "")) == RING_ID:
			has_ring = true
			var ring_entry_icon: String = str(entry.get("icon_path", ""))
			ring_icon_ok = (
				ring_entry_icon == "res://assets/cards/item_skeleton_ring.png"
				and load(ring_entry_icon) != null
			)
			var ring_ids: Array = entry.get("recipient_ids", []) as Array
			ring_recipient_ok = ring.get("hero") != null and ring_ids.size() == 1 and str(ring_ids[0]) == str((ring.get("hero") as Object).id)
	var ok: bool = (
		bool(resolved.get("ok", false))
		and (reason == "allies_won" or reason == "heroes_won")
		and gold_after == gold_before + 15
		and ring.get("hero") != null
		and str(item.get("id", "")) == RING_ID
		and str(item.get("icon_path", "")) == "res://assets/cards/item_skeleton_ring.png"
		and magie_bonus == 3
		and has_gold
		and has_ring
		and gold_recipients_ok
		and ring_recipient_ok
		and ring_icon_ok
		and gold_icon_ok
		and last_rewards.size() == rewards.size()
	)
	if ok:
		_ok("victoire C00020 : +15 or + Ring (skeleton_ring, magie +3)")
	else:
		_fail(
			"victoire C00020 (ok=%s reason=%s gold %d→%d ring=%s magie=%s rewards=%s last=%s)"
			% [
				str(resolved.get("ok", false)),
				reason,
				gold_before,
				gold_after,
				str(item.get("id", "")),
				str(magie_bonus),
				str(rewards),
				str(last_rewards),
			]
		)


func _check_ring_bonus_carrier_detach_and_save() -> void:
	_prep_stairway()
	if not _trigger_dilemma():
		_fail("Ring bonus : dilemme non déclenché")
		return
	_buff_heroes_for_victory()
	var combat: Variant = _dilemma_card("C00020")
	_gs.call("resolve_dilemma_choice", combat)

	var ring: Dictionary = _find_ring_on_group()
	var carrier: Variant = ring.get("hero")
	var slot: int = int(ring.get("slot", -1))
	if carrier == null or slot < 0:
		_fail("Ring bonus : item absent après victoire")
		return

	var group: Variant = _gs.call("get_active_group")
	var others_before: Dictionary = {}
	for hero_entry in group.heroes:
		var other: Variant = hero_entry
		if other == null or other == carrier:
			continue
		other.recompute_stats()
		others_before[str(other.id)] = float(other.stats.get("magie", 0))

	_gs.call("detach_hero_item", carrier, slot)
	carrier.recompute_stats()
	var magie_without: float = float(carrier.stats.get("magie", 0))
	var ring_item: Dictionary = _gs.call("make_skeleton_ring_item") as Dictionary
	var ring_icon_path: String = str(ring_item.get("icon_path", ""))
	var ring_tex: Texture2D = load(ring_icon_path) as Texture2D if ring_icon_path != "" else null
	if ring_icon_path == "res://assets/cards/item_skeleton_ring.png" and ring_tex != null:
		_ok("make_skeleton_ring_item : icon_path item_skeleton_ring.png")
	else:
		_fail(
			"make_skeleton_ring_item icon_path (%s load=%s)"
			% [ring_icon_path, str(ring_tex != null)]
		)
	var attached: bool = bool(_gs.call("attach_item_to_hero", carrier, ring_item))
	carrier.recompute_stats()
	var magie_with: float = float(carrier.stats.get("magie", 0))
	var others_ok := true
	for hero_entry2 in group.heroes:
		var other2: Variant = hero_entry2
		if other2 == null or other2 == carrier:
			continue
		other2.recompute_stats()
		var before_m: float = float(others_before.get(str(other2.id), 0.0))
		if not is_equal_approx(float(other2.stats.get("magie", 0)), before_m):
			others_ok = false

	var bd: Dictionary = StatBreakdownLib.for_hero(carrier, "magie")
	var ring_mod := false
	var other_mod := false
	for m in bd.get("modifiers", []):
		if str(m.get("source", "")) == "Ring" and int(m.get("amount", 0)) == 3:
			ring_mod = true
		if str(m.get("source", "")) == "Other":
			other_mod = true

	if attached and is_equal_approx(magie_with, magie_without + 3.0) and others_ok:
		_ok("Ring : +3 magie uniquement sur le porteur")
	else:
		_fail(
			"Ring porteur (attached=%s magie %.1f→%.1f others_ok=%s)"
			% [str(attached), magie_without, magie_with, str(others_ok)]
		)

	if ring_mod and not other_mod and StatBreakdownLib.sums_to_total(bd):
		_ok("breakdown magie : ligne Ring +3")
	else:
		_fail("breakdown magie Ring (mods=%s)" % str(bd.get("modifiers", [])))

	var found_after_reattach: Dictionary = _find_ring_on_group()
	var slot_after: int = int(found_after_reattach.get("slot", -1))
	_gs.call("detach_hero_item", carrier, slot_after)
	carrier.recompute_stats()
	var magie_detached: float = float(carrier.stats.get("magie", 0))
	if is_equal_approx(magie_detached, magie_without) and not _group_has_ring():
		_ok("Ring retiré : +0 magie")
	else:
		_fail(
			"Ring retrait (magie=%s want=%s ring=%s)"
			% [str(magie_detached), str(magie_without), str(_group_has_ring())]
		)

	## Rééquipe pour la persistance sauvegarde / chargement.
	_gs.call("attach_item_to_hero", carrier, ring_item)
	carrier.recompute_stats()
	var magie_saved: float = float(carrier.stats.get("magie", 0))
	var carrier_id: String = str(carrier.id)
	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("Ring save : fichier temp absent")
		return
	_gs.call("load_campaign")
	var loaded_ring: Dictionary = _find_ring_on_group()
	var loaded_hero: Variant = loaded_ring.get("hero")
	var loaded_item: Dictionary = loaded_ring.get("item", {}) as Dictionary
	var loaded_magie_bonus: int = 0
	if typeof(loaded_item.get("stat_bonuses", {})) == TYPE_DICTIONARY:
		loaded_magie_bonus = int(
			(loaded_item.get("stat_bonuses", {}) as Dictionary).get("magie", 0)
		)
	var loaded_ok: bool = (
		loaded_hero != null
		and str(loaded_hero.id) == carrier_id
		and str(loaded_item.get("id", "")) == RING_ID
		and loaded_magie_bonus == 3
		and is_equal_approx(float(loaded_hero.stats.get("magie", 0)), magie_saved)
	)
	## Un seul Ring dans le groupe (pas de doublon après load).
	var ring_count := 0
	var loaded_group: Variant = _gs.call("get_active_group")
	if loaded_group != null:
		for hero_entry3 in loaded_group.heroes:
			var h3: Variant = hero_entry3
			if h3 == null:
				continue
			for i3 in range(h3.item_slots.size()):
				var v3: Variant = h3.item_slots[i3]
				if typeof(v3) == TYPE_DICTIONARY and str((v3 as Dictionary).get("id", "")) == RING_ID:
					ring_count += 1
	if loaded_ok and ring_count == 1:
		_ok("Ring : persistance save/load (+3 magie, sans doublon)")
	else:
		_fail(
			"Ring save/load (hero=%s magie=%s bonus=%s count=%s)"
			% [
				str(loaded_hero.id) if loaded_hero != null else "null",
				str(loaded_hero.stats.get("magie", "?")) if loaded_hero != null else "?",
				str(loaded_magie_bonus),
				str(ring_count),
			]
		)


func _check_wall_holds_nat_free_plus_10_once() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 0)
	var gold_before: int = _leader_gold()
	if not _leave_stairway_by_voyage():
		_fail("mur intact : départ Escalier (Voyage)")
		return
	var gold_after: int = _leader_gold()
	if gold_after == gold_before + 10 and bool(_gs.get("stairway_shiny_gold_claimed")):
		_ok("mur intact + Nat non bloqué : +10 or")
	else:
		_fail(
			"mur intact +10 or (gold %d→%d claimed=%s step=%s)"
			% [
				gold_before,
				gold_after,
				str(_gs.get("stairway_shiny_gold_claimed")),
				str(_gs.get("current_step")),
			]
		)

	## Un seul octroi : un tour suivant hors Escalier n'ajoute pas encore +10.
	_gs.call("resolve_turn")
	if _leader_gold() == gold_after:
		_ok("mur intact : +10 or une seule fois")
	else:
		_fail("mur intact : +10 or une seule fois (gold=%s want=%s)" % [_leader_gold(), gold_after])


func _check_nat_blocked_zero_gold() -> void:
	_prep_stairway()
	_gs.set("stairway_wall_break_force", 0)
	var niches: Variant = _niches_card()
	if niches == null:
		_fail("Nat bloqué : carte fouille_niches")
		return
	var activated: Dictionary = _gs.call("activate_card", niches) as Dictionary
	if not bool(activated.get("ok", false)):
		_fail("Nat bloqué : activation B00009 (%s)" % str(activated.get("message", "")))
		return
	var gold_before: int = _leader_gold()
	if not _leave_stairway_by_voyage():
		_fail("Nat bloqué : départ Escalier (Voyage)")
		return
	if _leader_gold() == gold_before and not _group_has_ring():
		_ok("Nat bloqué par B00009 : 0 or")
	else:
		_fail(
			"Nat bloqué : 0 or (gold %d→%d ring=%s)"
			% [gold_before, _leader_gold(), str(_group_has_ring())]
		)


func _check_flee_or_defeat_no_rewards() -> void:
	## Fuite C00021 : ni +15, ni Ring, ni +10.
	_prep_stairway()
	var gold_flee_before: int = _leader_gold()
	if not _trigger_dilemma():
		_fail("fuite C00021 : dilemme non déclenché")
		return
	var flee: Variant = _dilemma_card("C00021")
	var flee_res: Dictionary = _gs.call("resolve_dilemma_choice", flee) as Dictionary
	var flee_cr: Dictionary = flee_res.get("combat_result", {}) as Dictionary
	if (
		bool(flee_res.get("ok", false))
		and _leader_gold() == gold_flee_before
		and not _group_has_ring()
		and not flee_cr.has("rewards")
	):
		_ok("fuite C00021 : ni +15 or, ni Ring, ni +10 or")
	else:
		_fail(
			"fuite C00021 (ok=%s gold %d→%d ring=%s rewards=%s)"
			% [
				str(flee_res.get("ok", false)),
				gold_flee_before,
				_leader_gold(),
				str(_group_has_ring()),
				str(flee_cr.get("rewards", null)),
			]
		)

	## Défaite C00020 : rester sur place, aucune récompense Escalier.
	_prep_stairway()
	var gold_defeat_before: int = _leader_gold()
	if not _trigger_dilemma():
		_fail("défaite C00020 : dilemme non déclenché")
		return
	_kill_heroes()
	var combat: Variant = _dilemma_card("C00020")
	var defeat_res: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	var defeat_cr: Dictionary = defeat_res.get("combat_result", {}) as Dictionary
	var defeat_reason: String = str(defeat_cr.get("end_reason", ""))
	var gold_after_defeat: int = _leader_gold()
	var gold_ok: bool = gold_after_defeat < 0 or gold_after_defeat == gold_defeat_before
	if (
		bool(defeat_res.get("ok", false))
		and defeat_reason == "enemies_won"
		and int(_gs.get("current_step")) == int(_gs.Step.STAIRWAY)
		and gold_ok
		and not _group_has_ring()
		and not bool(_gs.get("stairway_shiny_gold_claimed"))
		and not defeat_cr.has("rewards")
	):
		_ok("défaite C00020 : ni +15 or, ni Ring, ni +10 or")
	else:
		_fail(
			"défaite C00020 (ok=%s reason=%s step=%s gold %d→%d ring=%s claimed=%s rewards=%s)"
			% [
				str(defeat_res.get("ok", false)),
				defeat_reason,
				str(_gs.get("current_step")),
				gold_defeat_before,
				gold_after_defeat,
				str(_group_has_ring()),
				str(_gs.get("stairway_shiny_gold_claimed")),
				str(defeat_cr.get("rewards", null)),
			]
		)
