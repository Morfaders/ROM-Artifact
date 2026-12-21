extends SceneTree

## Items rattachés aux héros (Gourde / générique) + Repas consommable : slots, save, UI.

const CardDataScript := preload("res://scripts/cards/card_data.gd")
const ChurchDeckScript := preload("res://scripts/cards/church_deck.gd")
const PortraitItemSlots := preload("res://scripts/ui/portrait_item_slots.gd")
const TEST_SAVE := "user://test_items_heros.json"
const REAL_SAVE := "user://save.json"
const GOURDE_ICON := "res://assets/cards/bonus_gourde.png"

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _saved_path: String = ""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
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
	_add_start_companions()

	_check_gourde_on_hero_1()
	_check_repas_consumable()
	_check_items_on_different_heroes()
	_check_slots_full_refused()
	_check_generic_card()
	_check_save_load_restart()
	await _check_ui_path_and_display()

	_cleanup()
	_finish()


func _cleanup() -> void:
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


func _make_gourde() -> CardData:
	return ChurchDeckScript.make_gourde()


func _make_repas() -> CardData:
	return ChurchDeckScript.make_repas()


func _unlock_post_combat_cards() -> void:
	## RM179 : Repas/Voyage exigent un combat terminé dans le lieu courant.
	if _gs != null and _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")


func _add_start_companions() -> void:
	_unlock_post_combat_cards()
	var gi: int = int(_gs.get("active_group_index"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_prince_hero"))
	_gs.call("add_hero_to_group", gi, _gs.call("make_doublure_hero"))


func _active_group() -> Variant:
	return _gs.call("get_active_group")


func _hero(index: int) -> Variant:
	var group: Variant = _active_group()
	if group == null or index < 0 or index >= group.heroes.size():
		return null
	return group.heroes[index]


func _clear_bonus_flags() -> void:
	var group: Variant = _active_group()
	if group == null:
		return
	group.bonus_used_this_turn = {}
	group.group_action_used_this_turn = false
	for hero_entry in group.heroes:
		hero_entry.bonus_action_used_this_turn = false


func _clear_used_card(card_id: String) -> void:
	var group: Variant = _active_group()
	if group == null:
		return
	group.used_card_ids.erase(card_id)
	group.bonus_used_this_turn.erase(card_id)


func _gourde_item_dict() -> Dictionary:
	return _make_gourde().to_item_dict() as Dictionary


func _item_count(hero: Variant) -> int:
	if hero == null:
		return 0
	var n := 0
	for i in range(_gs.ITEM_SLOT_COUNT):
		if hero.has_item_in_slot(i):
			n += 1
	return n


func _first_item(hero: Variant) -> Variant:
	if hero == null:
		return null
	for i in range(_gs.ITEM_SLOT_COUNT):
		if hero.has_item_in_slot(i):
			return hero.item_slots[i]
	return null


func _slot_dicts(hero: Variant) -> Array:
	var out: Array = []
	if hero == null:
		return out
	for i in range(_gs.ITEM_SLOT_COUNT):
		if typeof(hero.item_slots[i]) == TYPE_DICTIONARY:
			out.append(hero.item_slots[i])
	return out


func _check_gourde_on_hero_1() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var gourde: CardData = _make_gourde()
	var h1: Variant = _hero(1)
	var h0: Variant = _hero(0)
	var h2: Variant = _hero(2)
	if h1 == null:
		_fail("Gourde héros 1 : groupe")
		return
	var cargo_base: int = int(h1.stats.get("cargo", 0))
	var cargo0: int = int(h0.stats.get("cargo", 0))
	var cargo2: int = int(h2.stats.get("cargo", 0))

	var r1: Dictionary = _gs.call("activate_card", gourde, -1, [1]) as Dictionary
	if not bool(r1.get("ok", false)):
		_fail("Gourde héros 1 activée")
		return
	_ok("Gourde héros 1 activée")

	var item: Variant = _first_item(h1)
	var item_ok := (
		typeof(item) == TYPE_DICTIONARY
		and str(item.get("id", "")) == "gourde"
		and str(item.get("name", "")) == "Flask"
		and str(item.get("icon_path", "")).ends_with("bonus_gourde.png")
		and str(item.get("effect_text", "")).find("+10 Cargo") >= 0
		and str(item.get("lifetime", "")) == "persistent"
	)
	if item_ok and _item_count(h1) == 1:
		_ok("Gourde : item dict dans un slot du héros 1")
	else:
		_fail("Gourde : item dict dans un slot du héros 1")

	if _item_count(h0) == 0 and _item_count(h2) == 0:
		_ok("Gourde : autres héros sans item")
	else:
		_fail("Gourde : autres héros sans item")

	if int(h1.cargo_bonus) == 10 and int(h0.cargo_bonus) == 0 and int(h2.cargo_bonus) == 0:
		_ok("Gourde : cargo_bonus +10 sur héros 1 seulement")
	else:
		_fail(
			"Gourde : cargo_bonus (h1=%d h0=%d h2=%d)"
			% [int(h1.cargo_bonus), int(h0.cargo_bonus), int(h2.cargo_bonus)]
		)

	if int(h1.stats.get("cargo", -1)) == cargo_base + 10:
		_ok("Gourde : stat cargo = base + 10 (pas +20)")
	else:
		_fail(
			"Gourde : stat cargo = base + 10 (base=%d got=%s)"
			% [cargo_base, str(h1.stats.get("cargo", null))]
		)
	if int(h0.stats.get("cargo", -1)) == cargo0 and int(h2.stats.get("cargo", -1)) == cargo2:
		_ok("Gourde : cargo des autres inchangé")
	else:
		_fail("Gourde : cargo des autres inchangé")

	_gs.call("end_turn")
	var gate_next: Dictionary = _gs.call("can_activate_card", gourde, -1, [1]) as Dictionary
	var refused_next: bool = (
		not bool(gate_next.get("ok", true))
		and str(gate_next.get("reason", "")) == "Card already used"
		and bool(_gs.call("is_card_held_out_of_hand", gourde))
	)
	if refused_next:
		_ok("Gourde refusée au tour suivant (déjà utilisée)")
	else:
		_fail("Gourde refusée au tour suivant (déjà utilisée)")
	## Empilement items : 2ᵉ Gourde via attach (carte unique, pas rejouable).
	_gs.call("attach_item_to_hero", h1, _gourde_item_dict())
	if _item_count(h1) == 2 and int(h1.cargo_bonus) == 20:
		_ok("2 Gourdes : 2 items, cargo_bonus +20")
	else:
		_fail(
			"2 Gourdes : 2 items / +20 (count=%d bonus=%d)"
			% [_item_count(h1), int(h1.cargo_bonus)]
		)


func _check_repas_consumable() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var gourde: CardData = _make_gourde()
	var repas: CardData = _make_repas()
	var h1: Variant = _hero(1)
	var h2: Variant = _hero(2)
	if h1 == null or h2 == null:
		_fail("Repas setup héros")
		return

	if not bool(repas.grants_item) and repas.category == CardDataScript.Category.UPGRADE:
		_ok("make_repas().grants_item == false, category UPGRADE")
	else:
		_fail(
			"make_repas().grants_item == false, category UPGRADE (grants=%s cat=%s)"
			% [str(repas.grants_item), str(repas.category)]
		)
	if str(repas.panel_description()) == "[Consumable] a hot meal to recover strength":
		_ok("Repas panel_description [Consommable] + texte exact")
	else:
		_fail("Repas panel_description [Consommable] + texte exact")
	if str(gourde.panel_description()) == "[Item] a flask lying around in the church":
		_ok("Gourde panel_description [Objet] + texte exact")
	else:
		_fail("Gourde panel_description [Objet] + texte exact")

	_gs.call("activate_card", gourde, -1, [1])
	h2.hp = 50
	h2.max_hp = 100
	h2.stamina = 40
	h2.max_stamina = 100
	var hp_other: int = int(h1.hp)
	var stam_other: int = int(h1.stamina)

	_clear_bonus_flags()
	var r: Dictionary = _gs.call("activate_card", repas, -1, [2]) as Dictionary
	if not bool(r.get("ok", false)):
		_fail("Repas héros 2 activé")
		return
	_ok("Repas héros 2 activé")

	## PV/endurance bas → restauration 100 % ; autres héros inchangés.
	var heal_ok := (
		int(h2.hp) == int(h2.max_hp)
		and int(h2.stamina) == int(h2.max_stamina)
		and int(h2.hp) == 100
		and int(h2.stamina) == 100
	)
	var others_ok := int(h1.hp) == hp_other and int(h1.stamina) == stam_other
	var no_item := _item_count(h2) == 0
	if no_item:
		_ok("Repas : aucun item dans item_slots (consommable)")
	else:
		_fail("Repas : aucun item dans item_slots (consommable)")
	if heal_ok and others_ok:
		_ok("Repas : 100%% PV/endurance ciblés, autres inchangés")
	else:
		_fail("Repas : 100%% PV/endurance ciblés, autres inchangés")

	_gs.call("end_turn")
	if _item_count(h2) == 0 and _item_count(h1) == 1:
		_ok("end_turn : aucun item Repas, Gourde conservée")
	else:
		_fail(
			"end_turn : aucun item Repas, Gourde conservée (h2=%d h1=%d)"
			% [_item_count(h2), _item_count(h1)]
		)

	## Carte déjà utilisée : 2ᵉ activation refusée (même après clear flags de tour).
	_clear_bonus_flags()
	var gate2: Dictionary = _gs.call("can_activate_card", _make_repas(), -1, [2]) as Dictionary
	if (
		not bool(gate2.get("ok", true))
		and str(gate2.get("reason", "")) == "Card already used"
	):
		_ok("Repas déjà utilisée refusée (used_card_ids)")
	else:
		_fail("Repas déjà utilisée refusée (used_card_ids)")


func _check_items_on_different_heroes() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var h0: Variant = _hero(0)
	var h1: Variant = _hero(1)
	var h2: Variant = _hero(2)

	_gs.call("activate_card", _make_gourde(), -1, [0])
	_gs.call("activate_card", _make_repas(), -1, [1])
	## 2ᵉ Gourde via attach (carte déjà utilisée) ; Repas ne laisse pas d'item.
	_gs.call("attach_item_to_hero", h2, _gourde_item_dict())

	var ok0 := (
		_item_count(h0) == 1
		and typeof(_first_item(h0)) == TYPE_DICTIONARY
		and str(_first_item(h0).get("id", "")) == "gourde"
	)
	## Repas consommable : héros 1 sans item.
	var ok1 := _item_count(h1) == 0
	var ok2 := (
		_item_count(h2) == 1
		and typeof(_first_item(h2)) == TYPE_DICTIONARY
		and str(_first_item(h2).get("id", "")) == "gourde"
	)
	if ok0 and ok1 and ok2:
		_ok("Gourdes sur héros 0/2, Repas sans item sur héros 1")
	else:
		_fail(
			"Gourdes sur héros 0/2, Repas sans item (counts %d/%d/%d)"
			% [_item_count(h0), _item_count(h1), _item_count(h2)]
		)


func _check_slots_full_refused() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var h0: Variant = _hero(0)
	if h0 == null:
		_fail("slots pleins : héros")
		return
	## Remplit 3 slots sans passer par activate (évite bonus_used).
	for i in range(3):
		var filler: Dictionary = {
			"id": "filler_%d" % i,
			"name": "Filler",
			"icon_path": "",
			"effect_text": "",
			"lifetime": "persistent",
			"stat_bonuses": {},
		}
		_gs.call("attach_item_to_hero", h0, filler)
	var cargo_before: int = int(h0.cargo_bonus)
	var hp_before: int = int(h0.hp)
	_clear_bonus_flags()
	var gourde: CardData = _make_gourde()
	var gate: Dictionary = _gs.call("can_activate_card", gourde, -1, [0]) as Dictionary
	var reason: String = str(gate.get("reason", ""))
	var refused: bool = not bool(gate.get("ok", true)) and reason.find("No free slot") >= 0
	var result: Dictionary = _gs.call("activate_card", gourde, -1, [0]) as Dictionary
	var no_effect := (
		not bool(result.get("ok", true))
		and int(h0.cargo_bonus) == cargo_before
		and int(h0.hp) == hp_before
		and _item_count(h0) == 3
	)
	## Carte non consommée : bonus_used ne doit pas être posé.
	var group: Variant = _active_group()
	var not_consumed: bool = not bool(group.bonus_used_this_turn.get("gourde", false))
	if refused and no_effect and not_consumed:
		_ok("slots pleins : Gourde refusée Plus de place, aucun effet, carte non consommée")
	else:
		_fail(
			"slots pleins : Gourde refusée (ok=%s reason=%s consumed=%s)"
			% [str(gate.get("ok")), reason, str(not not_consumed)]
		)

	## Repas consommable : activable malgré slots pleins, soigne, aucun item ajouté.
	h0.max_hp = 100
	h0.hp = 50
	h0.max_stamina = 100
	h0.stamina = 40
	_clear_bonus_flags()
	var repas: CardData = _make_repas()
	var gate_repas: Dictionary = _gs.call("can_activate_card", repas, -1, [0]) as Dictionary
	var r_repas: Dictionary = _gs.call("activate_card", repas, -1, [0]) as Dictionary
	var repas_ok := (
		bool(gate_repas.get("ok", false))
		and bool(r_repas.get("ok", false))
		and int(h0.hp) == int(h0.max_hp)
		and int(h0.stamina) == int(h0.max_stamina)
		and _item_count(h0) == 3
	)
	if repas_ok:
		_ok("slots pleins : Repas activable, soigne, n'ajoute pas d'item")
	else:
		_fail(
			"slots pleins : Repas activable (gate=%s ok=%s count=%d)"
			% [str(gate_repas.get("ok")), str(r_repas.get("ok")), _item_count(h0)]
		)


func _check_generic_card() -> void:
	_gs.call("restart_campaign")
	_add_start_companions()
	var card: CardData = CardDataScript.new(
		"test_item",
		"Item Test",
		CardDataScript.CardType.BONUS,
		"Item de test générique.",
		"Bonus cargo de test.",
		0,
		"noop_generic",
		"Activer",
		CardDataScript.Category.TRESOR
	)
	card.needs_target = true
	card.max_targets = 1
	card.portrait_path = "res://assets/cards/bonus_gourde.png"
	var chips: Array[String] = ["+5 Cargo test"]
	card.effect_chips = chips
	card.grants_item = true
	card.item_lifetime = "persistent"
	card.item_stat_bonuses = {"cargo": 5}

	var h0: Variant = _hero(0)
	var cargo_before: int = int(h0.cargo_bonus)
	var r: Dictionary = _gs.call("activate_card", card, -1, [0]) as Dictionary
	var item: Variant = _first_item(h0)
	var ok := (
		bool(r.get("ok", false))
		and typeof(item) == TYPE_DICTIONARY
		and str(item.get("id", "")) == "test_item"
		and str(item.get("name", "")) == "Item Test"
		and str(item.get("effect_text", "")).find("+5 Cargo test") >= 0
		and int(h0.cargo_bonus) == cargo_before + 5
	)
	if ok:
		_ok("carte factice grants_item via mécanisme générique")
	else:
		_fail("carte factice grants_item via mécanisme générique")


func _check_save_load_restart() -> void:
	_gs.call("restart_campaign")
	## Gourde sur le héros de départ ; compagnons conservés au load.
	_add_start_companions()
	_gs.call("activate_card", _make_gourde(), -1, [0])
	_gs.call("activate_card", _make_repas(), -1, [2])
	var h0: Variant = _hero(0)
	var bonus_before: int = int(h0.cargo_bonus)
	var item0_before: Dictionary = (_first_item(h0) as Dictionary).duplicate(true)

	_gs.call("save_campaign")
	if not FileAccess.file_exists(TEST_SAVE):
		_fail("save item_slots écrit")
		return
	_ok("save item_slots écrit")

	var loaded: bool = bool(_gs.call("load_campaign"))
	h0 = _hero(0)
	var item0: Variant = _first_item(h0)
	var group_after: Variant = _gs.call("get_active_group")
	var same: bool = (
		loaded
		and group_after != null
		and group_after.heroes.size() == 3
		and _hero(1) != null
		and _hero(2) != null
		and h0 != null
		and int(h0.cargo_bonus) == bonus_before
		and typeof(item0) == TYPE_DICTIONARY
		and str(item0.get("id", "")) == str(item0_before.get("id", ""))
		and str(item0.get("name", "")) == str(item0_before.get("name", ""))
		and str(item0.get("lifetime", "")) == "persistent"
		and _item_count(_hero(2)) == 0
	)
	if same:
		_ok("save→load : Gourde + cargo h0 conservés ; compagnons restaurés")
	else:
		_fail(
			"save→load : Gourde h0 (bonus %d→%s size=%s)"
			% [
				bonus_before,
				str(int(h0.cargo_bonus) if h0 else -1),
				str(_gs.call("get_active_group").heroes.size() if loaded else "?"),
			]
		)

	## Ancienne sauvegarde sans champ item_slots (3 colonnes cargo → seule la 1re s'applique).
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify({"version": 1, "step": 0, "docks_theme": 0, "cargo_bonus": [[5, 10, 0]]})
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	h0 = _hero(0)
	_add_start_companions()
	var h1: Variant = _hero(1)
	var legacy_ok := (
		loaded
		and _item_count(h0) == 0
		and int(h0.cargo_bonus) == 5
		and h1 != null
		and int(h1.cargo_bonus) == 0
		and _item_count(h1) == 0
	)
	if legacy_ok:
		_ok("legacy sans item_slots → slots vides, cargo h0 seul, extras ignorées")
	else:
		_fail("legacy sans item_slots → slots vides")

	## Champ corrompu.
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"cargo_bonus": [[0, 0, 0]],
				"item_slots": "corrupt",
			}
		)
	)
	file = null
	_gs.call("restart_campaign")
	var h0_tmp: Variant = _hero(0)
	if h0_tmp != null:
		h0_tmp.item_slots[0] = {
			"id": "tmp",
			"name": "T",
			"icon_path": "",
			"effect_text": "",
			"lifetime": "persistent",
			"stat_bonuses": {},
		}
	loaded = bool(_gs.call("load_campaign"))
	var corrupt_ok := loaded and _item_count(_hero(0)) == 0 and _hero(1) == null
	if corrupt_ok:
		_ok("item_slots corrompu → slots vides sans crash")
	else:
		_fail("item_slots corrompu → slots vides sans crash")

	## Dict incomplet dans un slot.
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"cargo_bonus": [[0, 0, 0]],
				"item_slots": [[[{"id": "x"}, "", ""], ["", "", ""], ["", "", ""]]],
			}
		)
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	if loaded and _item_count(_hero(0)) == 0:
		_ok("item dict incomplet → slots vides sans crash")
	else:
		_fail("item dict incomplet → slots vides sans crash")

	## Ancienne sauvegarde avec un Repas dans un slot → slot vide, Gourde conservée.
	var legacy_repas_item: Dictionary = {
		"id": "repas",
		"name": "Repas",
		"icon_path": "res://assets/cards/bonus_repas.png",
		"effect_text": "+10% ♥ PV",
		"lifetime": "turn",
		"stat_bonuses": {},
	}
	var legacy_gourde_item: Dictionary = {
		"id": "gourde",
		"name": "Gourde",
		"icon_path": GOURDE_ICON,
		"effect_text": "+10 Cargo",
		"lifetime": "persistent",
		"stat_bonuses": {"cargo": 10},
	}
	file = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{
				"version": 1,
				"step": 0,
				"docks_theme": 0,
				"cargo_bonus": [[10, 0, 0]],
				"item_slots": [
					[
						[legacy_repas_item, legacy_gourde_item, ""],
						["", "", ""],
						["", "", ""],
					]
				],
			}
		)
	)
	file = null
	loaded = bool(_gs.call("load_campaign"))
	var h0_legacy: Variant = _hero(0)
	## Solo : Repas stripé sur h0, Gourde conservée ; colonnes héros 1/2 ignorées.
	var repas_stripped := (
		loaded
		and _hero(1) == null
		and _item_count(h0_legacy) == 1
		and typeof(_first_item(h0_legacy)) == TYPE_DICTIONARY
		and str(_first_item(h0_legacy).get("id", "")) == "gourde"
		and int(h0_legacy.cargo_bonus) == 10
	)
	if repas_stripped:
		_ok("legacy item Repas → slot vide, Gourde conservée")
	else:
		_fail(
			"legacy item Repas → slot vide (h0=%d)"
			% [_item_count(h0_legacy)]
		)

	_gs.call("restart_campaign")
	_add_start_companions()
	_gs.call("activate_card", _make_gourde(), -1, [0])
	_gs.call("activate_card", _make_repas(), -1, [1])
	_gs.call("restart_campaign")
	var all_empty := (
		_item_count(_hero(0)) == 0
		and _item_count(_hero(1)) == 0
		and _item_count(_hero(2)) == 0
		and int(_hero(0).cargo_bonus) == 0
	)
	if all_empty:
		_ok("restart_campaign → slots et cargo vides")
	else:
		_fail("restart_campaign → slots et cargo vides")


func _check_ui_path_and_display() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("UI : load main.tscn")
		return
	var main: Control = packed.instantiate() as Control
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _i in range(6):
		await process_frame

	_gs.call("restart_campaign")
	_add_start_companions()
	for _i in range(4):
		await process_frame
	if main.has_method("_refresh_portraits"):
		main.call("_refresh_portraits")
	await process_frame

	var char_detail: Control = main.get_node_or_null("%CharacterDetailPanel") as Control
	var card_detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if card_detail == null:
		card_detail = main.find_child("CardDetailPanel", true, false) as Control
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	var loc: Control = step_host.get_child(0) as Control if step_host != null and step_host.get_child_count() > 0 else null
	var hand: Control = loc.get_node_or_null("CardHand") as Control if loc != null else null
	if hand == null and loc != null:
		hand = loc.find_child("CardHand", true, false) as Control
	if char_detail == null or card_detail == null or hand == null:
		_fail("UI : panneaux / main")
		main.queue_free()
		return

	## Chemin réel : ouvrir Gourde, cibler héros 1, Activer.
	var idx_gourde := _find_card_index(hand, "gourde")
	if idx_gourde < 0:
		_fail("UI : carte Gourde en main")
		main.queue_free()
		return
	_open_card(hand, idx_gourde)
	await _await_open(card_detail)
	_click_target(card_detail, 1)
	await process_frame
	await process_frame
	var action_btn: Button = card_detail.find_child("ActionButton", true, false) as Button
	if action_btn == null or action_btn.disabled:
		_fail("UI : ActionButton Gourde")
		main.queue_free()
		return
	action_btn.pressed.emit()
	for _i in range(6):
		await process_frame

	var h1: Variant = _hero(1)
	var h0: Variant = _hero(0)
	var ui_attach_ok := (
		_item_count(h1) == 1
		and typeof(_first_item(h1)) == TYPE_DICTIONARY
		and str(_first_item(h1).get("id", "")) == "gourde"
		and int(h1.cargo_bonus) == 10
		and _item_count(h0) == 0
	)
	if ui_attach_ok:
		_ok("UI CardDetailPanel : Gourde → héros 1 (même résultat que a)")
	else:
		_fail("UI CardDetailPanel : Gourde → héros 1")

	## Affichage fiche héros 1 (image seule + popup survol).
	char_detail.call("open_hero", h1)
	await process_frame
	await process_frame
	var slot0: Control = char_detail.find_child("ItemSlot0", true, false) as Control
	var icon: TextureRect = slot0.find_child("ItemIcon", true, false) as TextureRect if slot0 else null
	var cargo_lbl: Label = null
	var stats_grid: Node = char_detail.find_child("StatsGrid", true, false)
	if stats_grid != null:
		for child in stats_grid.get_children():
			var sl: Label = child.find_child("StatLabel", true, false) as Label
			if sl != null and sl.text == "Cargo":
				cargo_lbl = child.find_child("StatValue", true, false) as Label
				break
	var icon_ok := icon != null and icon.visible and icon.texture != null
	if icon_ok and icon.texture.resource_path != "":
		icon_ok = str(icon.texture.resource_path).ends_with("bonus_gourde.png")
	elif icon_ok:
		## Texture chargée sans resource_path : vérifier via item.
		icon_ok = true
	var no_text_ok := true
	if slot0 != null:
		for n in slot0.find_children("*", "Label", true, false):
			if (n as CanvasItem).visible:
				no_text_ok = false
				break
	var popup: Control = char_detail.find_child("HoverDetailPopup", true, false) as Control
	var title_lbl: Label = popup.find_child("HoverDetailTitle", true, false) as Label if popup else null
	var body_lbl: Label = popup.find_child("HoverDetailBody", true, false) as Label if popup else null
	var hover_ok := false
	if slot0 != null and popup != null and title_lbl != null and body_lbl != null:
		slot0.mouse_entered.emit()
		await process_frame
		await process_frame
		hover_ok = (
			popup.visible
			and title_lbl.text == "Flask"
			and body_lbl.text.find("+10 Cargo") >= 0
		)
		slot0.mouse_exited.emit()
		await process_frame
	var cargo_ok := cargo_lbl != null and cargo_lbl.text.find("58") >= 0 ## tank floor(40×1,2)=48 + 10
	if icon_ok and no_text_ok and hover_ok and cargo_ok:
		_ok("fiche héros 1 : icône seule + hover Gourde/+10 Cargo + cargo 58")
	else:
		_fail(
			"fiche héros 1 (icon=%s no_text=%s hover=%s cargo=%s)"
			% [str(icon_ok), str(no_text_ok), str(hover_ok), cargo_lbl.text if cargo_lbl else "?"]
		)

	## Autre héros : cases vides (pas de texte ni icône).
	char_detail.call("open_hero", h0)
	await process_frame
	await process_frame
	var other_empty := true
	for i in range(3):
		var cell: Control = char_detail.find_child("ItemSlot%d" % i, true, false) as Control
		if cell == null:
			other_empty = false
			continue
		for n2 in cell.find_children("*", "Label", true, false):
			if (n2 as CanvasItem).visible:
				other_empty = false
		var ic: TextureRect = cell.find_child("ItemIcon", true, false) as TextureRect
		if ic != null and ic.visible:
			other_empty = false
	var cargo0_lbl: Label = null
	if stats_grid != null:
		stats_grid = char_detail.find_child("StatsGrid", true, false)
		for child2 in stats_grid.get_children():
			var sl2: Label = child2.find_child("StatLabel", true, false) as Label
			if sl2 != null and sl2.text == "Cargo":
				cargo0_lbl = child2.find_child("StatValue", true, false) as Label
				break
	var cargo0_ok := cargo0_lbl != null and cargo0_lbl.text.find("36") >= 0 ## mdps floor(30×1,2)
	if other_empty and cargo0_ok:
		_ok("fiche autre héros : slots vides, cargo inchangé")
	else:
		_fail("fiche autre héros : slots vides, cargo inchangé")

	## Fiche déjà ouverte pendant activation → refresh immédiat.
	char_detail.call("open_hero", h0)
	await process_frame
	_clear_bonus_flags()
	_clear_used_card("gourde")
	## Remet la gourde utilisable pour cibler héros 0 (fiche ouverte).
	var g2: CardData = _make_gourde()
	_gs.call("activate_card", g2, -1, [0])
	await process_frame
	await process_frame
	slot0 = char_detail.find_child("ItemSlot0", true, false) as Control
	icon = slot0.find_child("ItemIcon", true, false) as TextureRect if slot0 else null
	popup = char_detail.find_child("HoverDetailPopup", true, false) as Control
	title_lbl = popup.find_child("HoverDetailTitle", true, false) as Label if popup else null
	body_lbl = popup.find_child("HoverDetailBody", true, false) as Label if popup else null
	var live_ok := icon != null and icon.visible
	if live_ok and slot0 != null:
		for n3 in slot0.find_children("*", "Label", true, false):
			if (n3 as CanvasItem).visible:
				live_ok = false
	if live_ok and slot0 != null and popup != null and title_lbl != null and body_lbl != null:
		slot0.mouse_entered.emit()
		await process_frame
		await process_frame
		live_ok = (
			popup.visible
			and title_lbl.text == "Flask"
			and body_lbl.text == "+10 Cargo"
			and body_lbl.text.find("[Objet]") < 0
		)
		slot0.mouse_exited.emit()
		await process_frame
	if live_ok:
		_ok("fiche ouverte : refresh immédiat après activation")
	else:
		_fail("fiche ouverte : refresh immédiat après activation")

	## Bande portrait : slot rempli pour le bon héros.
	var portrait_row: HBoxContainer = main.get_node_or_null("%PortraitRow") as HBoxContainer
	var strip_ok := false
	var strip_other_empty := false
	var strip_bottom_up := false
	var strip_width_ok := false
	if portrait_row != null and portrait_row.get_child_count() > 1:
		var slot_h1: Control = portrait_row.get_child(1) as Control
		var slot_h0: Control = portrait_row.get_child(0) as Control
		var strip1: VBoxContainer = _find_item_strip(slot_h1)
		var strip0: VBoxContainer = _find_item_strip(slot_h0)
		if strip1 != null and strip0 != null:
			var cell1: Panel = strip1.get_node_or_null("ItemSlot0") as Panel
			var cell0: Panel = strip0.get_node_or_null("ItemSlot0") as Panel
			strip_ok = cell1 != null and PortraitItemSlots.is_cell_filled(cell1)
			## h0 a aussi une gourde maintenant → case pleine attendue aussi.
			## Vérifie plutôt héros 2 (doublure) vide.
			var slot_h2: Control = portrait_row.get_child(2) as Control
			var strip2: VBoxContainer = _find_item_strip(slot_h2)
			var cell2: Panel = strip2.get_node_or_null("ItemSlot0") as Panel if strip2 else null
			strip_other_empty = cell2 != null and not PortraitItemSlots.is_cell_filled(cell2)
			## h1 doit avoir case 0 pleine (gourde initiale).
			strip_ok = strip_ok and cell0 != null and PortraitItemSlots.is_cell_filled(cell0)
			## ItemSlot0 (1er item) = case du bas de la bande.
			if cell0 != null and strip0.get_child_count() >= 3:
				var bottom_child: Control = strip0.get_child(strip0.get_child_count() - 1) as Control
				strip_bottom_up = bottom_child == cell0
			## Largeur de la bande ≈ 8 px.
			strip_width_ok = absf(strip0.size.x - 8.0) <= 1.0 and absf(strip1.size.x - 8.0) <= 1.0
	if strip_ok and strip_other_empty:
		_ok("bande portrait : cases pleines héros équipés, vide ailleurs")
	else:
		_fail("bande portrait : cases pleines héros équipés, vide ailleurs")
	if strip_bottom_up:
		_ok("bande portrait : ItemSlot0 est la case du bas")
	else:
		_fail("bande portrait : ItemSlot0 est la case du bas")
	if strip_width_ok:
		_ok("bande portrait : largeur ≈ 8 px")
	else:
		_fail("bande portrait : largeur ≈ 8 px")
	## Infobulle slot : effect_text seul (sans [Objet]), chaîne stockée intacte.
	var tip_ok := false
	if portrait_row != null and portrait_row.get_child_count() > 0:
		var strip_tip: VBoxContainer = _find_item_strip(portrait_row.get_child(0) as Control)
		var cell_tip: Panel = strip_tip.get_node_or_null("ItemSlot0") as Panel if strip_tip else null
		var tip: String = str(cell_tip.tooltip_text) if cell_tip != null else ""
		var stored: String = ""
		var h0_tip: Variant = _hero(0)
		if h0_tip != null and typeof(_first_item(h0_tip)) == TYPE_DICTIONARY:
			stored = str((_first_item(h0_tip) as Dictionary).get("effect_text", ""))
		tip_ok = tip.find("[Objet]") < 0 and tip.find("+10 Cargo") >= 0 and stored == "+10 Cargo"
	if tip_ok:
		_ok("bande portrait : tooltip +10 Cargo sans [Objet], effect_text stocké intact")
	else:
		_fail("bande portrait : tooltip +10 Cargo sans [Objet], effect_text stocké intact")

	## Repas consommable : soigne sans apparaître en item (fiche + bande).
	_clear_bonus_flags()
	_clear_used_card("repas")
	var h2_ui: Variant = _hero(2)
	h2_ui.max_hp = 100
	h2_ui.hp = 50
	h2_ui.max_stamina = 100
	h2_ui.stamina = 40
	_gs.call("activate_card", _make_repas(), -1, [2])
	await process_frame
	await process_frame
	var repas_no_item := (
		_item_count(h2_ui) == 0
		and int(h2_ui.hp) == int(h2_ui.max_hp)
		and int(h2_ui.stamina) == int(h2_ui.max_stamina)
	)
	char_detail.call("open_hero", h2_ui)
	await process_frame
	await process_frame
	var fiche_empty := true
	for i_slot in range(3):
		var cell_r: Control = char_detail.find_child("ItemSlot%d" % i_slot, true, false) as Control
		if cell_r == null:
			fiche_empty = false
			continue
		var ic_r: TextureRect = cell_r.find_child("ItemIcon", true, false) as TextureRect
		if ic_r != null and ic_r.visible:
			fiche_empty = false
	var bande_empty := false
	if portrait_row != null and portrait_row.get_child_count() > 2:
		var slot_h2b: Control = portrait_row.get_child(2) as Control
		var strip_h2: VBoxContainer = _find_item_strip(slot_h2b)
		var cell_h2: Panel = strip_h2.get_node_or_null("ItemSlot0") as Panel if strip_h2 else null
		bande_empty = cell_h2 != null and not PortraitItemSlots.is_cell_filled(cell_h2)
	if repas_no_item and fiche_empty and bande_empty:
		_ok("Repas UI : soigne, pas d'item fiche ni bande portrait")
	else:
		_fail(
			"Repas UI : soigne sans item (data=%s fiche=%s bande=%s)"
			% [str(repas_no_item), str(fiche_empty), str(bande_empty)]
		)

	main.queue_free()
	for _i in range(3):
		await process_frame


func _find_item_strip(slot: Control) -> VBoxContainer:
	if slot == null:
		return null
	var by_unique: VBoxContainer = slot.get_node_or_null("%ItemSlots") as VBoxContainer
	if by_unique != null:
		return by_unique
	return slot.find_child("ItemSlots", true, false) as VBoxContainer


func _find_card_index(hand: Control, card_id: String) -> int:
	var cards: Array = []
	if hand.has_method("get_card_controls"):
		cards = hand.call("get_card_controls") as Array
	else:
		for child in hand.get_children():
			if child is Control and str(child.name).begins_with("Card_"):
				cards.append(child)
	for i in range(cards.size()):
		var data: CardData = cards[i].get_meta("card") as CardData
		if data != null and data.id == card_id:
			return i
	return -1


func _open_card(hand: Control, index: int) -> void:
	var cards: Array = []
	if hand.has_method("get_card_controls"):
		cards = hand.call("get_card_controls") as Array
	if index < 0 or index >= cards.size():
		return
	var node: Control = cards[index] as Control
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


func _click_target(detail: Control, index: int) -> void:
	## Assure la sélection (ne pas toggle-off si déjà présélectionné).
	var raw: Variant = detail.get("_selected_targets") if detail != null else null
	if typeof(raw) == TYPE_ARRAY and (raw as Array).has(index):
		return
	var slot: Control = detail.find_child("TargetSlot_%d" % index, true, false) as Control
	if slot == null:
		return
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	slot.gui_input.emit(ev)
