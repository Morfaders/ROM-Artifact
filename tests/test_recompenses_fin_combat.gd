extends SceneTree

## Overlay de fin de combat : bloc Rewards après victoire C00020.
## N'écrit jamais dans user://save.json.

const LocationDecks := preload("res://scripts/cards/location_decks.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")

const TEST_SAVE := "user://test_recompenses_fin_combat.json"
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

	await _check_victory_c00020_shows_rewards()
	await _check_victory_nat_only_present()
	await _check_defeat_c00020_hides_rewards()
	await _check_flee_hides_rewards()
	await _check_guardian_combat_hides_rewards()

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


func _wait_frames(n: int) -> void:
	for _i in range(mini(n, 30)):
		await process_frame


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


func _dilemma_card(card_id: String) -> Variant:
	for c in LocationDecks.make_stairway_dilemma_cards():
		if c != null and str(c.id) == card_id:
			return c
	return null


func _trigger_dilemma() -> bool:
	_gs.set("stairway_wall_break_force", 1)
	_gs.call("resolve_turn")
	return bool(_gs.call("has_pending_dilemma"))


func _make_overlay() -> Control:
	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", 1000.0)
	return overlay


func _show_end(overlay: Control, result: Dictionary) -> void:
	overlay.call("start_combat", result)
	overlay.set("_cancel_auto", true)
	await _wait_frames(2)
	overlay.call("skip_to_end")
	await _wait_frames(2)


func _collect_label_texts(node: Node, out: PackedStringArray) -> void:
	if node == null:
		return
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_label_texts(child, out)


func _rewards_block_visible(overlay: Control) -> bool:
	var block: CanvasItem = overlay.find_child("CombatRewards", true, false) as CanvasItem
	return block != null and block.visible and block.is_visible_in_tree()


func _any_hero_reward_card_visible(overlay: Control) -> bool:
	if overlay == null:
		return false
	return _find_visible_reward_card(overlay) != null


func _find_visible_reward_card(node: Node) -> Control:
	if node == null:
		return null
	if str(node.name) == "RewardsStack" and node is CanvasItem:
		var stack: CanvasItem = node as CanvasItem
		if (
			stack.visible
			and stack.is_visible_in_tree()
			and (node as Control).get_child_count() > 0
		):
			return node as Control
	for child in node.get_children():
		var found: Control = _find_visible_reward_card(child)
		if found != null:
			return found
	return null


func _slot_reward_card(slot: Node) -> Control:
	if slot == null:
		return null
	var stack: CanvasItem = slot.find_child("RewardsStack", true, false) as CanvasItem
	if stack == null or not stack.visible or not stack.is_visible_in_tree():
		return null
	if (stack as Control).get_child_count() <= 0:
		return null
	return stack as Control


func _visible_reward_icons(card: Node) -> Array:
	var out: Array = []
	_collect_visible_reward_icons(card, out)
	return out


func _collect_visible_reward_icons(node: Node, out: Array) -> void:
	if node == null:
		return
	if node is TextureRect:
		var icon: TextureRect = node as TextureRect
		if icon.visible and icon.is_visible_in_tree() and icon.texture != null:
			out.append(icon)
	for child in node.get_children():
		_collect_visible_reward_icons(child, out)


func _ally_slot_by_id(overlay: Control, hero_id: String) -> Node:
	if overlay == null:
		return null
	var row: Node = overlay.find_child("AllySlots", true, false)
	if row == null:
		return null
	for child in row.get_children():
		if str(child.get_meta("combatant_id", "")) == hero_id:
			return child
	return null


func _portrait_frame_rect(slot: Node) -> Rect2:
	if slot == null:
		return Rect2()
	var frame: Control = slot.find_child("PortraitFrame", true, false) as Control
	if frame == null:
		return Rect2()
	return frame.get_global_rect()


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	if a.size.x <= 0.0 or a.size.y <= 0.0 or b.size.x <= 0.0 or b.size.y <= 0.0:
		return false
	return a.intersects(b)


func _reward_block_centered_on_portrait(slot: Node, reward_block: Control) -> bool:
	if slot == null or reward_block == null:
		return false
	var portrait_rect: Rect2 = _portrait_frame_rect(slot)
	var reward_rect: Rect2 = reward_block.get_global_rect()
	if portrait_rect.size.x <= 0.0 or portrait_rect.size.y <= 0.0:
		return false
	if reward_rect.size.x <= 0.0 or reward_rect.size.y <= 0.0:
		return false
	var dx: float = absf(reward_rect.get_center().x - portrait_rect.get_center().x)
	var dy: float = absf(reward_rect.get_center().y - portrait_rect.get_center().y)
	return dx <= 8.0 and dy <= 8.0


func _slot_flee_logo_visible(slot: Node) -> bool:
	if slot == null:
		return false
	var logo: CanvasItem = slot.find_child("FleeLogo", true, false) as CanvasItem
	return logo != null and logo.visible and logo.is_visible_in_tree()


func _icon_path_of(icon: TextureRect) -> String:
	if icon == null or icon.texture == null:
		return ""
	return str(icon.texture.resource_path)


func _slot_has_gold_icon(slot: Node) -> bool:
	var stack: Control = _slot_reward_card(slot)
	if stack == null:
		return false
	for icon_v in _visible_reward_icons(stack):
		if _icon_path_of(icon_v as TextureRect) == "res://assets/icons/currencies/or.png":
			return true
	return false


func _texts_contain_forbidden_reward_words(texts: PackedStringArray) -> bool:
	for t in texts:
		var s: String = str(t)
		if s.find("Gold") >= 0:
			return true
		if s.find("Ring") >= 0:
			return true
		if s.find("Magic +3") >= 0:
			return true
		if s.find("(Magic +3)") >= 0:
			return true
	return false


func _reward_entry(rewards: Array, kind: String) -> Dictionary:
	for entry_v in rewards:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_v as Dictionary
		if str(entry.get("type", "")) == kind:
			return entry
	return {}


func _recipient_ids(entry: Dictionary) -> Array:
	var raw: Variant = entry.get("recipient_ids", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var out: Array = []
	for rid in raw as Array:
		out.append(str(rid))
	return out


func _hero_has_ring(hero: Variant) -> bool:
	if hero == null:
		return false
	for i in range(hero.item_slots.size()):
		var value: Variant = hero.item_slots[i]
		if typeof(value) == TYPE_DICTIONARY and str((value as Dictionary).get("id", "")) == RING_ID:
			return true
	return false


func _hero_by_id(hero_id: String) -> Variant:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return null
	for hero_entry in group.heroes:
		if hero_entry != null and str(hero_entry.id) == hero_id:
			return hero_entry
	return null


func _combatant_fled(result: Dictionary, hero_id: String) -> bool:
	for snap_v in result.get("combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		if str(snap.get("id", "")) == hero_id:
			return bool(snap.get("fled", false))
	return false


func _rewards_contain_gold_and_ring(rewards: Array) -> bool:
	var has_gold := false
	var has_ring := false
	for entry_v in rewards:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_v as Dictionary
		if str(entry.get("type", "")) == "gold" and int(entry.get("amount", 0)) == 15:
			has_gold = true
		if (
			str(entry.get("type", "")) == "item"
			and str(entry.get("id", "")) == RING_ID
			and str(entry.get("name", "")) == "Ring"
		):
			has_ring = true
	return has_gold and has_ring


func _prep_two_flee_nat_present() -> void:
	var group: Variant = _gs.call("get_active_group")
	if group == null:
		return
	for hero_entry in group.heroes:
		if hero_entry == null:
			continue
		if hero_entry.stats is Dictionary:
			if str(hero_entry.id) == "doublure":
				hero_entry.hp = int(hero_entry.max_hp)
				hero_entry.stats["force"] = 400.0
				hero_entry.stats["initiative"] = 300.0
				hero_entry.stats["dexterite"] = 80.0
			else:
				## Sous le seuil de fuite, initiative haute : fuient avant le tour de Nat.
				hero_entry.hp = 1
				hero_entry.stats["initiative"] = 500.0 if str(hero_entry.id) == "player_group" else 450.0
				hero_entry.stats["force"] = 1.0
				hero_entry.stats["dexterite"] = 1.0


func _check_victory_c00020_shows_rewards() -> void:
	_prep_stairway()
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
	var last: Dictionary = _gs.get("last_combat_result") as Dictionary
	var rewards: Array = combat_result.get("rewards", []) as Array
	var last_rewards: Array = last.get("rewards", []) as Array
	var reason: String = str(combat_result.get("end_reason", ""))
	if (
		(reason == "allies_won" or reason == "heroes_won")
		and _rewards_contain_gold_and_ring(rewards)
		and _rewards_contain_gold_and_ring(last_rewards)
	):
		_ok("victoire C00020 : rewards 15 or + skeleton_ring")
	else:
		_fail(
			"victoire C00020 rewards (reason=%s rewards=%s last=%s)"
			% [reason, str(rewards), str(last_rewards)]
		)
		return

	var ring_entry: Dictionary = _reward_entry(rewards, "item")
	var ring_icon_path: String = str(ring_entry.get("icon_path", ""))
	var ring_tex: Texture2D = load(ring_icon_path) as Texture2D if ring_icon_path != "" else null
	if ring_icon_path == "res://assets/cards/item_skeleton_ring.png" and ring_tex != null:
		_ok("victoire C00020 : icon_path Ring item_skeleton_ring.png")
	else:
		_fail(
			"victoire C00020 icon_path Ring (%s load=%s)"
			% [ring_icon_path, str(ring_tex != null)]
		)

	var overlay: Control = _make_overlay()
	await _show_end(overlay, combat_result)
	await _wait_frames(2)
	var texts := PackedStringArray()
	_collect_label_texts(overlay, texts)
	var joined: String = " | ".join(texts)
	var gold_text_ok: bool = "+15" in texts and not _texts_contain_forbidden_reward_words(texts)
	if (
		not _rewards_block_visible(overlay)
		and _any_hero_reward_card_visible(overlay)
		and gold_text_ok
	):
		_ok("overlay victoire : +15 et or.png, sans Gold / Ring")
	else:
		_fail(
			"overlay victoire textes (block=%s card=%s texts=%s)"
			% [str(_rewards_block_visible(overlay)), str(_any_hero_reward_card_visible(overlay)), joined]
		)

	var gold_icon_ok := false
	var ally_row: Node = overlay.find_child("AllySlots", true, false)
	if ally_row != null:
		for ally_slot in ally_row.get_children():
			if _slot_has_gold_icon(ally_slot):
				gold_icon_ok = true
				break
	if gold_icon_ok:
		_ok("overlay victoire : icône or.png sur les portraits receveurs")
	else:
		_fail("overlay victoire : icône or.png absente")

	var ring_overlay_ok := false
	var ring_tint_ok := false
	if ally_row != null:
		for ally_slot_r in ally_row.get_children():
			var stack_r: Control = _slot_reward_card(ally_slot_r)
			if stack_r == null:
				continue
			for icon_v in _visible_reward_icons(stack_r):
				var icon: TextureRect = icon_v as TextureRect
				if icon == null or icon.texture == null:
					continue
				if str(icon.texture.resource_path) == "res://assets/cards/item_skeleton_ring.png":
					ring_overlay_ok = true
					ring_tint_ok = icon.modulate == Color.WHITE and icon.self_modulate == Color.WHITE
	if ring_overlay_ok and ring_tint_ok:
		_ok("overlay victoire : icône item_skeleton_ring.png sans teinte ni texte")
	else:
		_fail(
			"overlay victoire icône Ring (visible=%s untinted=%s texts=%s)"
			% [str(ring_overlay_ok), str(ring_tint_ok), joined]
		)

	var centered_ok := true
	var centered_n: int = 0
	if ally_row != null:
		for ally_slot_c in ally_row.get_children():
			var stack_c: Control = _slot_reward_card(ally_slot_c)
			if stack_c == null:
				continue
			centered_n += 1
			if not _reward_block_centered_on_portrait(ally_slot_c, stack_c):
				centered_ok = false
	if centered_ok and centered_n > 0:
		_ok("overlay victoire : récompenses centrées sur les portraits")
	else:
		_fail("overlay victoire : récompenses non centrées (n=%d)" % centered_n)

	var flee_wrong := false
	if ally_row != null:
		for ally_slot_f in ally_row.get_children():
			var hid: String = str(ally_slot_f.get_meta("combatant_id", ""))
			var fled_h: bool = _combatant_fled(combat_result, hid)
			var logo_h: bool = _slot_flee_logo_visible(ally_slot_f)
			if fled_h != logo_h:
				flee_wrong = true
	var enemy_row_v: Node = overlay.find_child("EnemySlots", true, false)
	if enemy_row_v != null:
		for enemy_slot_f in enemy_row_v.get_children():
			var eid: String = str(enemy_slot_f.get_meta("combatant_id", ""))
			var fled_e: bool = _combatant_fled(combat_result, eid)
			var logo_e: bool = _slot_flee_logo_visible(enemy_slot_f)
			if fled_e != logo_e:
				flee_wrong = true
	if not flee_wrong:
		_ok("overlay victoire : botte de fuite seulement si fled")
	else:
		_fail("overlay victoire : botte de fuite incohérente avec fled")
	overlay.queue_free()
	await _wait_frames(1)


func _check_victory_nat_only_present() -> void:
	_prep_stairway()
	if not _trigger_dilemma():
		_fail("victoire Nat seul : dilemme non déclenché")
		return
	_prep_two_flee_nat_present()
	var gold_before: Dictionary = {}
	var group_before: Variant = _gs.call("get_active_group")
	if group_before != null:
		for hero_b in group_before.heroes:
			if hero_b != null:
				gold_before[str(hero_b.id)] = int(hero_b.gold)
	var combat: Variant = _dilemma_card("C00020")
	if combat == null:
		_fail("victoire Nat seul : carte absente")
		return
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	var combat_result: Dictionary = resolved.get("combat_result", {}) as Dictionary
	var reason: String = str(combat_result.get("end_reason", ""))
	var fled_player: bool = _combatant_fled(combat_result, "player_group")
	var fled_monk: bool = _combatant_fled(combat_result, "monk")
	var fled_nat: bool = _combatant_fled(combat_result, "doublure")
	if not ((reason == "allies_won" or reason == "heroes_won") and fled_player and fled_monk and not fled_nat):
		_fail(
			"victoire Nat seul : prérequis fuite (reason=%s fled p/m/n=%s/%s/%s)"
			% [reason, str(fled_player), str(fled_monk), str(fled_nat)]
		)
		return
	_ok("victoire Nat seul : 2 fuites + Nat présent")

	var rewards: Array = combat_result.get("rewards", []) as Array
	var gold_entry: Dictionary = _reward_entry(rewards, "gold")
	var ring_entry: Dictionary = _reward_entry(rewards, "item")
	var gold_ids: Array = _recipient_ids(gold_entry)
	var ring_ids: Array = _recipient_ids(ring_entry)
	var nat: Variant = _hero_by_id("doublure")
	var player: Variant = _hero_by_id("player_group")
	var monk: Variant = _hero_by_id("monk")
	var nat_gold_ok: bool = nat != null and int(nat.gold) == int(gold_before.get("doublure", 0)) + 15
	var others_gold_ok: bool = (
		player != null
		and monk != null
		and int(player.gold) == int(gold_before.get("player_group", 0))
		and int(monk.gold) == int(gold_before.get("monk", 0))
	)
	var ring_ok: bool = _hero_has_ring(nat) and not _hero_has_ring(player) and not _hero_has_ring(monk)
	if (
		gold_ids.size() == 1
		and str(gold_ids[0]) == "doublure"
		and ring_ids.size() == 1
		and str(ring_ids[0]) == "doublure"
		and nat_gold_ok
		and others_gold_ok
		and ring_ok
	):
		_ok("victoire Nat seul : or + Ring uniquement sur Nat")
	else:
		_fail(
			"victoire Nat seul attribution (gold_ids=%s ring_ids=%s nat_gold=%s others=%s ring=%s)"
			% [str(gold_ids), str(ring_ids), str(nat_gold_ok), str(others_gold_ok), str(ring_ok)]
		)
		return

	var overlay: Control = _make_overlay()
	await _show_end(overlay, combat_result)
	await _wait_frames(2)
	var nat_slot: Node = _ally_slot_by_id(overlay, "doublure")
	var player_slot: Node = _ally_slot_by_id(overlay, "player_group")
	var monk_slot: Node = _ally_slot_by_id(overlay, "monk")
	var nat_card: Control = _slot_reward_card(nat_slot)
	var icons: Array = _visible_reward_icons(nat_card)
	if nat_card != null and icons.size() == 2:
		_ok("encart Nat : 2 TextureRect visibles")
	else:
		_fail("encart Nat icônes (card=%s icons=%d)" % [str(nat_card != null), icons.size()])
	if _slot_reward_card(player_slot) == null and _slot_reward_card(monk_slot) == null:
		_ok("aucun encart sur les slots enfuis")
	else:
		_fail("encart encore visible sur un héros enfui")

	var nat_texts := PackedStringArray()
	_collect_label_texts(overlay, nat_texts)
	if "+15" in nat_texts and not _texts_contain_forbidden_reward_words(nat_texts) and _slot_has_gold_icon(nat_slot):
		_ok("encart Nat : +15 + or.png, sans Gold / Ring")
	else:
		_fail("encart Nat textes/icônes (%s)" % " | ".join(nat_texts))

	if nat_card != null and _reward_block_centered_on_portrait(nat_slot, nat_card):
		_ok("encart Nat : récompenses centrées sur le portrait")
	else:
		_fail("encart Nat : récompenses non centrées")

	var flee_nat_ok: bool = (
		not _slot_flee_logo_visible(nat_slot)
		and _slot_flee_logo_visible(player_slot)
		and _slot_flee_logo_visible(monk_slot)
	)
	if flee_nat_ok:
		_ok("botte de fuite : seulement les héros fled")
	else:
		_fail(
			"botte de fuite Nat seul (nat=%s player=%s monk=%s)"
			% [
				str(_slot_flee_logo_visible(nat_slot)),
				str(_slot_flee_logo_visible(player_slot)),
				str(_slot_flee_logo_visible(monk_slot)),
			]
		)

	var overlap := false
	if nat_card != null:
		var card_rect: Rect2 = nat_card.get_global_rect()
		var others: Array = [player_slot, monk_slot]
		var enemy_row: Node = overlay.find_child("EnemySlots", true, false)
		if enemy_row != null:
			for enemy_slot in enemy_row.get_children():
				others.append(enemy_slot)
		for other_slot in others:
			if _rects_overlap(card_rect, _portrait_frame_rect(other_slot)):
				overlap = true
	if nat_card != null and not overlap:
		_ok("encart Nat : pas de chevauchement avec les autres portraits")
	else:
		_fail("encart Nat chevauche un autre portrait")
	overlay.queue_free()
	await _wait_frames(1)


func _check_defeat_c00020_hides_rewards() -> void:
	_prep_stairway()
	if not _trigger_dilemma():
		_fail("défaite C00020 : dilemme non déclenché")
		return
	_kill_heroes()
	var combat: Variant = _dilemma_card("C00020")
	var resolved: Dictionary = _gs.call("resolve_dilemma_choice", combat) as Dictionary
	var combat_result: Dictionary = resolved.get("combat_result", {}) as Dictionary
	if str(combat_result.get("end_reason", "")) == "enemies_won" and not combat_result.has("rewards"):
		_ok("défaite C00020 : pas de rewards dans le résultat")
	else:
		_fail(
			"défaite C00020 rewards (reason=%s rewards=%s)"
			% [str(combat_result.get("end_reason", "")), str(combat_result.get("rewards", null))]
		)
		return

	var overlay: Control = _make_overlay()
	await _show_end(overlay, combat_result)
	if not _rewards_block_visible(overlay) and not _any_hero_reward_card_visible(overlay):
		_ok("défaite C00020 : aucun encart de récompense")
	else:
		_fail("défaite C00020 : encart de récompense encore visible")
	overlay.queue_free()
	await _wait_frames(1)


func _check_flee_hides_rewards() -> void:
	_prep_stairway()
	if not _trigger_dilemma():
		_fail("fuite C00021 : dilemme non déclenché")
		return
	var flee: Variant = _dilemma_card("C00021")
	var flee_res: Dictionary = _gs.call("resolve_dilemma_choice", flee) as Dictionary
	var flee_cr: Dictionary = flee_res.get("combat_result", {}) as Dictionary
	if bool(flee_res.get("ok", false)) and flee_cr.is_empty():
		_ok("fuite C00021 : pas de combat_result / pas de rewards")
	else:
		_fail("fuite C00021 (ok=%s combat_result=%s)" % [str(flee_res.get("ok", false)), str(flee_cr)])

	var flee_overlay_result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "no_one_left",
		"card_id": "C00020",
		"rounds": [],
		"combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 40, "max_hp": 100, "fled": true, "alive": true},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 20, "max_hp": 80, "fled": false, "alive": true},
		],
		"initial_combatants": [
			{"id": "a1", "name": "a1", "team": "ally", "classe": "mdps", "hp": 100, "max_hp": 100, "portrait_path": ""},
			{"id": "e1", "name": "e1", "team": "enemy", "classe": "tank", "hp": 80, "max_hp": 80, "portrait_path": ""},
		],
	}
	var overlay: Control = _make_overlay()
	await _show_end(overlay, flee_overlay_result)
	if not _rewards_block_visible(overlay) and not _any_hero_reward_card_visible(overlay):
		_ok("fuite : aucun encart de récompense")
	else:
		_fail("fuite : encart de récompense encore visible")
	overlay.queue_free()
	await _wait_frames(1)


func _check_guardian_combat_hides_rewards() -> void:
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
		_fail("combat sans récompense : carte Fée absente")
		return
	_gs.call("select_pending_group_action", combat_card)
	var resolved: Dictionary = _gs.call("resolve_turn") as Dictionary
	var combat_result: Dictionary = resolved.get("combat_result", {}) as Dictionary
	if combat_result.is_empty():
		_fail("combat Fée : combat_result vide")
		return
	if not combat_result.has("rewards"):
		_ok("combat Fée : pas de rewards")
	else:
		_fail("combat Fée : rewards inattendus (%s)" % str(combat_result.get("rewards")))
		return

	var overlay: Control = _make_overlay()
	await _show_end(overlay, combat_result)
	if not _rewards_block_visible(overlay) and not _any_hero_reward_card_visible(overlay):
		_ok("combat sans récompense : aucun encart")
	else:
		_fail("combat sans récompense : encart encore visible")
	overlay.queue_free()
	await _wait_frames(1)
