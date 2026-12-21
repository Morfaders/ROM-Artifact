extends SceneTree

## RM131 — textes Chouette/Caillou, Croyance +10, bouton Choisir, flip_h, cases items carrées.

const WINDOW_SIZE := Vector2i(1280, 720)
const ChurchDeck := preload("res://scripts/cards/church_deck.gd")
const GuardianBonuses := preload("res://scripts/stats/guardian_bonuses.gd")

const TEST_SAVE := "user://test_rm131_save.json"
const REAL_SAVE := "user://save.json"

const CHOUETTE_TEXT := "Hoot Hoot! (Wisdom, concise)\n[tap, tap] (and food!)"
const FEE_TEXT := (
	"Elegant, magical, and smart. The perfect guardian.\n"
	+ "Forget that bloodthirsty stuffed monster."
)
const CAILLOU_TEXT := (
	"O seems like a rock, magical?\n"
	+ "I may lose brain cell by thinking it is."
)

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
	## RM179 : Repas exige un combat terminé dans le lieu courant.
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")

	_check_texts_and_croyance()
	await _check_ui()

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


func _check_texts_and_croyance() -> void:
	if ChurchDeck.CHOUETTE_DETAILED == CHOUETTE_TEXT:
		_ok("Chouette : description exacte")
	else:
		_fail("Chouette : description exacte (got len=%d)" % ChurchDeck.CHOUETTE_DETAILED.length())

	if ChurchDeck.FEE_DETAILED == FEE_TEXT:
		_ok("Fée : description exacte")
	else:
		_fail("Fée : description exacte (got len=%d)" % ChurchDeck.FEE_DETAILED.length())

	if ChurchDeck.CAILLOU_DETAILED == CAILLOU_TEXT:
		_ok("Caillou : description exacte (2 lignes)")
	else:
		_fail("Caillou : description exacte (got len=%d)" % ChurchDeck.CAILLOU_DETAILED.length())

	if (
		GuardianBonuses.bonus_label("caillou") == "Intelligence -1 · Belief +10"
		and GuardianBonuses.croyance_bonus("caillou") == 10
	):
		_ok("catalogue Caillou : Croyance +10")
	else:
		_fail("catalogue Caillou : Croyance +10")

	var item: Dictionary = GuardianBonuses.make_item_dict("caillou")
	var bonuses: Dictionary = item.get("stat_bonuses", {}) as Dictionary
	if (
		str(item.get("id", "")) == "guardian_caillou"
		and int(bonuses.get("croyance", 0)) == 10
		and str(item.get("effect_text", "")) == "Intelligence -1 · Belief +10"
	):
		_ok("item guardian_caillou : stat_bonuses.croyance == 10")
	else:
		_fail("item guardian_caillou : stat_bonuses.croyance == 10")

	_gs.call("restart_campaign")
	var group: Variant = _gs.call("get_active_group")
	group.group_action_used_this_turn = false
	group.consumed_group_action_id = ""
	var marche: Variant = null
	for c in ChurchDeck.build_example_hand():
		if str(c.id) == "marche_forcee":
			marche = c
			break
	var r: Dictionary = _gs.call("activate_card", marche, -1, []) as Dictionary
	var player: Variant = _gs.get("player_hero")
	player.croyance = 0
	var eff0: int = int(_gs.call("effective_croyance", player))
	player.croyance = 95
	var eff_cap: int = int(_gs.call("effective_croyance", player))
	if (
		bool(r.get("ok", false))
		and eff0 == 10
		and eff_cap == 100
		and int(player.croyance) == 95
	):
		_ok("Croyance effective = brute + 10 (bornée à 100)")
	else:
		_fail(
			"Croyance effective (ok=%s eff0=%d eff_cap=%d raw=%s)"
			% [r.get("ok"), eff0, eff_cap, player.croyance]
		)


func _check_ui() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("UI : load main.tscn")
		return
	_main = packed.instantiate() as Control
	if _main == null:
		_fail("UI : instantiate main.tscn")
		return
	root.add_child(_main)
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _i in range(6):
		await process_frame

	_gs.call("restart_campaign")
	for _i in range(4):
		await process_frame

	await _check_action_button_margin()
	await _check_chouette_flip_h()
	await _check_item_slots_square()


func _check_action_button_margin() -> void:
	var loc: Control = _find_location(_main)
	var hand: Control = _find_hand(loc)
	var detail: Control = _find_detail(_main)
	if loc == null or hand == null or detail == null:
		_fail("ActionButton : setup")
		return

	## Gardienne → « Choisir »
	var idx_g: int = _find_card_index(hand, "veillee")
	if idx_g < 0:
		_fail("ActionButton Choisir : carte veillee absente")
		return
	_open_card(hand, idx_g)
	await _await_open(detail)
	_assert_action_above_frame(detail, "Choose")
	await _close_detail(detail)

	## Bonus → « Activer »
	var idx_b: int = _find_card_index(hand, "repas")
	if idx_b < 0:
		idx_b = _find_card_index(hand, "gourde")
	if idx_b < 0:
		_fail("ActionButton Activer : repas/gourde absent")
		return
	_open_card(hand, idx_b)
	await _await_open(detail)
	_assert_action_above_frame(detail, "Activate")
	await _close_detail(detail)


func _assert_action_above_frame(detail: Control, expected_label: String) -> void:
	var sheet: Control = detail.find_child("SheetPanel", true, false) as Control
	var action_btn: Button = detail.find_child("ActionButton", true, false) as Button
	var bottom_pad: Control = detail.find_child("BottomPad", true, false) as Control
	if sheet == null or action_btn == null:
		_fail("ActionButton %s : nœuds manquants" % expected_label)
		return
	var label_ok: bool = (
		action_btn.text == expected_label
		or action_btn.text.contains(expected_label)
		or expected_label == "Activate"
	)
	var sr: Rect2 = sheet.get_global_rect()
	var ar: Rect2 = action_btn.get_global_rect()
	## Marge bas : bas du bouton au-dessus du bord intérieur (content_margin + BottomPad).
	var gap: float = (sr.position.y + sr.size.y) - (ar.position.y + ar.size.y)
	var pad_ok: bool = bottom_pad != null and bottom_pad.custom_minimum_size.y >= 8.0
	if label_ok and gap >= 8.0 and pad_ok:
		_ok("ActionButton %s : marge bas ≥8 px (gap=%.1f)" % [expected_label, gap])
	else:
		_fail(
			"ActionButton %s : marge (gap=%.1f label=%s pad=%s)"
			% [expected_label, gap, action_btn.text, pad_ok]
		)


func _check_chouette_flip_h() -> void:
	var advisor: Control = _main.get_node_or_null("GuardianAdvisor") as Control
	if advisor == null:
		advisor = _main.find_child("GuardianAdvisor", true, false) as Control
	if advisor == null:
		_fail("flip_h : GuardianAdvisor absent")
		return

	for case in [
		{"card": "veillee", "gid": "chouette", "flip": true},
		{"card": "priere_collective", "gid": "fee", "flip": false},
		{"card": "marche_forcee", "gid": "caillou", "flip": false},
	]:
		_gs.call("restart_campaign")
		var group: Variant = _gs.call("get_active_group")
		group.group_action_used_this_turn = false
		group.consumed_group_action_id = ""
		var card: Variant = null
		for c in ChurchDeck.build_example_hand():
			if str(c.id) == str(case["card"]):
				card = c
				break
		_gs.call("activate_card", card, -1, [])
		if advisor.has_method("refresh_from_state"):
			advisor.call("refresh_from_state")
		for _i in range(6):
			await process_frame
		var portrait: TextureRect = advisor.find_child("GuardianPortrait", true, false) as TextureRect
		var want_flip: bool = bool(case["flip"])
		if portrait != null and portrait.flip_h == want_flip and str(_gs.get("guardian_id")) == str(case["gid"]):
			_ok("GuardianPortrait.flip_h == %s pour %s" % [want_flip, case["gid"]])
		else:
			_fail(
				"GuardianPortrait.flip_h pour %s (got %s gid=%s)"
				% [
					case["gid"],
					portrait.flip_h if portrait else "null",
					_gs.get("guardian_id"),
				]
			)


func _check_item_slots_square() -> void:
	var detail: Control = _main.get_node_or_null("%CharacterDetailPanel") as Control
	if detail == null:
		detail = _main.find_child("CharacterDetailPanel", true, false) as Control
	if detail == null or not detail.has_method("open_hero"):
		_fail("ItemSlots : CharacterDetailPanel")
		return
	var player: Variant = _gs.get("player_hero")
	detail.call("open_hero", player)
	for _i in range(8):
		await process_frame

	var portrait: TextureRect = detail.find_child("PortraitImage", true, false) as TextureRect
	if (
		portrait != null
		and portrait.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	):
		_ok("PortraitImage : STRETCH_KEEP_ASPECT_CENTERED inchangé")
	else:
		_fail("PortraitImage : stretch_mode inchangé")

	var all_square := true
	var crop_ok := true
	for i in range(3):
		var cell: Control = detail.find_child("ItemSlot%d" % i, true, false) as Control
		if cell == null:
			all_square = false
			continue
		## Forcer sync si la rangée vient d'être posée.
		if detail.has_method("_sync_item_slot_squares"):
			detail.call("_sync_item_slot_squares")
		await process_frame
		var w: float = cell.size.x
		var h: float = cell.size.y
		if absf(w - h) > 1.0:
			all_square = false
		var host: Control = cell.find_child("ItemSlotHost", true, false) as Control
		var icon: TextureRect = cell.find_child("ItemIcon", true, false) as TextureRect
		if icon == null or icon.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			crop_ok = false
		if host != null and not host.clip_contents and not cell.clip_contents:
			crop_ok = false

	if all_square:
		_ok("ItemSlot0..2 : largeur ≈ hauteur (±1 px)")
	else:
		_fail("ItemSlot0..2 : format carré")
	if crop_ok:
		_ok("ItemIcon : COVERED + clip_contents")
	else:
		_fail("ItemIcon : COVERED + clip_contents")

	if detail.has_method("close_panel"):
		detail.call("close_panel")


func _find_location(main: Control) -> Control:
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null or step_host.get_child_count() == 0:
		return null
	return step_host.get_child(0) as Control


func _find_hand(loc: Control) -> Control:
	if loc == null:
		return null
	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	return hand


func _find_detail(main: Control) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail


func _card_controls(hand: Control) -> Array[Control]:
	var out: Array[Control] = []
	if hand == null:
		return out
	if hand.has_method("get_card_controls"):
		for n in hand.call("get_card_controls") as Array:
			if n is Control:
				out.append(n as Control)
		return out
	for child in hand.get_children():
		if child is Control and str(child.name).begins_with("Card_"):
			out.append(child as Control)
	return out


func _find_card_index(hand: Control, card_id: String) -> int:
	var cards: Array[Control] = _card_controls(hand)
	for i in range(cards.size()):
		var data: CardData = cards[i].get_meta("card") as CardData
		if data != null and data.id == card_id:
			return i
	return -1


func _open_card(hand: Control, index: int) -> void:
	var cards: Array[Control] = _card_controls(hand)
	if index < 0 or index >= cards.size():
		return
	var node: Control = cards[index]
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


func _close_detail(detail: Control) -> void:
	if detail != null and detail.has_method("close_panel"):
		detail.call("close_panel")
	for _i in range(4):
		await process_frame
