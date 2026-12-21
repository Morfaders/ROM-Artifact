extends SceneTree

## Vérifie la structure commune Église / Escalier / Salle d'eau / Docks.

const LocationDecksScript := preload("res://scripts/cards/location_decks.gd")

var _failed: int = 0
var _passed: int = 0
var _gs: Node = null
var _temp_save: String = ""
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

	_temp_save = "user://test_ecrans_lieux_save.json"
	_saved_path = str(_gs.get("save_path"))
	_gs.set("save_path", _temp_save)
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)

	if _gs.has_method("restart_campaign"):
		_gs.call("restart_campaign")
	_gs.set("stairway_wall_break_force", 0)

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("load main.tscn")
		_finish()
		return
	var main: Control = packed.instantiate() as Control
	if main == null:
		_fail("instantiate main.tscn")
		_finish()
		return
	root.add_child(main)
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	await process_frame
	await process_frame

	var cases: Array[Dictionary] = [
		{
			"step": _gs.Step.CHURCH,
			"title": "Church",
			"expect_portraits": true,
			"next_step": _gs.Step.STAIRWAY,
			"expected_ids": [
				"priere_collective",
				"marche_forcee",
				"veillee",
				"repas",
				"gourde",
				"fin_du_tour",
			],
			"expected_titles": [
				"Collective Prayer",
				"Forced March",
				"Vigil",
				"Meal",
				"Flask",
				"End of Turn",
			],
		},
		{
			"step": _gs.Step.STAIRWAY,
			"title": "Stairway",
			"expect_portraits": false,
			"next_step": _gs.Step.WATER_CHAMBER,
			"expected_ids": [
				"fouille_niches",
				"B00010",
				"B00011",
				"voyage",
			],
			"expected_titles": [
				"Stop Nat from searching the niches",
				"Ask about the mission",
				"Ask who the little one is",
				"Travel",
			],
		},
		{
			"step": _gs.Step.WATER_CHAMBER,
			"title": "Water Chamber",
			"expect_portraits": false,
			"next_step": _gs.Step.SOUTERRAINS,
			## Sans fuite Escalier ni questions posées : Wait, C00025, C00026, Voyage.
			"expected_ids": [
				"water_wait",
				"C00025",
				"C00026",
				"voyage",
			],
			"expected_titles": [
				"Wait",
				"Ask about the mission",
				"Ask who Nat is",
				"Travel",
			],
		},
		{
			"step": _gs.Step.SOUTERRAINS,
			"title": "The Underground",
			"expect_portraits": false,
			"next_step": _gs.Step.DOCKS,
			"expected_ids": [
				"C00028",
				"C00029",
				"B00018",
			],
			"expected_titles": [
				"Continue to the Docks",
				"Camp and sleep in the Underground",
				"Eat a little something",
			],
		},
		{
			"step": _gs.Step.DOCKS,
			"title": "Docks",
			"expect_portraits": false,
			"next_step": _gs.Step.DOCKS,
			"expected_ids": [
				"reperer_quais",
				"negocier_passage",
				"charger_provisions",
				"repas",
				"gourde",
			],
			"expected_titles": [
				"Scout the piers",
				"Negotiate passage",
				"Load the supplies",
				"Meal",
				"Flask",
			],
		},
	]

	for case in cases:
		await _check_location(main, case)

	_check_location_card_effects()
	_check_voyage_card()
	await _check_stairway_hand_vs_church(main)

	main.queue_free()
	if FileAccess.file_exists(_temp_save):
		DirAccess.remove_absolute(_temp_save)
	if _saved_path != "":
		_gs.set("save_path", _saved_path)
	_finish()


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


func _check_location(main: Control, case: Dictionary) -> void:
	var step: Variant = case["step"]
	var title_text: String = str(case["title"])
	var expect_portraits: bool = bool(case["expect_portraits"])
	var next_step: Variant = case["next_step"]
	var expected_ids: Array = case.get("expected_ids", []) as Array
	var expected_titles: Array = case.get("expected_titles", []) as Array
	var empty_hand: bool = bool(case.get("empty_hand", false))
	var prefix: String = title_text

	## Voyage réutilisable à chaque lieu testé (used_card_ids / consumed persiste sinon).
	## Effacer AVANT set_step pour que la main soit construite avec Voyage.
	var group_reset: Variant = _gs.call("get_active_group")
	if group_reset != null:
		group_reset.used_card_ids.erase("voyage")
		group_reset.used_card_ids.erase("fin_du_tour")
		group_reset.group_action_used_this_turn = false
		group_reset.consumed_group_action_id = ""
	## C00015 : Tour 4 avant set_step pour que le refresh main voie Voyage déverrouillé.
	if int(step) == int(_gs.Step.WATER_CHAMBER):
		_gs.set("turn", 4)
	if _gs.has_method("set_step"):
		_gs.call("set_step", step)
	## RM179 : Voyage / Repas débloqués après un combat dans le lieu courant.
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	## Escalier : C00020 / C00021 seulement après un Next Turn déjà sur place.
	if int(step) == int(_gs.Step.STAIRWAY):
		await process_frame
		await process_frame
		var loc_arrive: Control = _find_step_scene(main)
		var hand_arrive: Control = null
		if loc_arrive != null:
			hand_arrive = loc_arrive.get_node_or_null("CardHand") as Control
			if hand_arrive == null:
				hand_arrive = loc_arrive.find_child("CardHand", true, false) as Control
		var arrive_ids: Array = []
		if hand_arrive != null and hand_arrive.has_method("get_cards"):
			for c_arr in hand_arrive.call("get_cards") as Array:
				if c_arr != null:
					arrive_ids.append(str(c_arr.id))
		var pending_arrive: Variant = _gs.call("get_pending_group_action") if _gs.has_method("get_pending_group_action") else null
		var voyage_shown: bool = arrive_ids.has("voyage") or (
			pending_arrive != null and str(pending_arrive.id) == "voyage"
		)
		if (
			not arrive_ids.has("C00020")
			and not arrive_ids.has("C00021")
			and voyage_shown
		):
			_ok("Escalier arrivée : pas de Combat/Fuite, Voyage affiché")
		else:
			_fail("Escalier arrivée : pas de Combat/Fuite, Voyage affiché (got %s pending=%s)" % [str(arrive_ids), str(pending_arrive.id) if pending_arrive != null else ""])
		## Next Turn sur place sans consommer le Voyage présélectionné.
		if _gs.has_method("cancel_pending_group_action"):
			_gs.call("cancel_pending_group_action")
		_gs.call("resolve_turn")
		if _gs.has_method("cancel_pending_group_action"):
			_gs.call("cancel_pending_group_action")
	await process_frame
	await process_frame
	await process_frame
	await process_frame

	var loc: Control = _find_step_scene(main)
	if loc == null:
		_fail("%s : scène de lieu présente" % prefix)
		return
	_ok("%s : scène de lieu présente" % prefix)

	var title: Label = loc.get_node_or_null("Title") as Label
	if title == null:
		title = loc.find_child("Title", true, false) as Label
	if title != null and title.text.strip_edges() == title_text:
		_ok("%s : Title '%s'" % [prefix, title_text])
	else:
		_fail(
			"%s : Title '%s' (got '%s')"
			% [prefix, title_text, title.text if title else "?"]
		)
	if title != null and title.get_global_rect().position.y <= 40.0:
		_ok("%s : Title en haut" % prefix)
	else:
		var ty: float = title.get_global_rect().position.y if title else -1.0
		_fail("%s : Title en haut (y=%.1f)" % [prefix, ty])

	var hand: Control = loc.get_node_or_null("CardHand") as Control
	if hand == null:
		hand = loc.find_child("CardHand", true, false) as Control
	if hand == null:
		_fail("%s : CardHand présent" % prefix)
		return
	_ok("%s : CardHand présent" % prefix)

	var cards: Array = []
	if hand.has_method("get_cards"):
		cards = hand.call("get_cards") as Array
	## Voyage présélectionné (Escalier) : hors main, présent dans le slot d'attente.
	if _gs.has_method("get_pending_group_action"):
		var pending_card: Variant = _gs.call("get_pending_group_action")
		if pending_card != null:
			var pending_id: String = str(pending_card.id)
			var already := false
			for existing in cards:
				if existing != null and str(existing.id) == pending_id:
					already = true
					break
			if not already and expected_ids.has(pending_id):
				var insert_at: int = expected_ids.find(pending_id)
				if insert_at < 0 or insert_at > cards.size():
					cards.append(pending_card)
				else:
					cards.insert(insert_at, pending_card)
	if empty_hand:
		await _check_empty_location_hand(main, loc, hand, cards, prefix)
		return
	var want_count: int = expected_ids.size()
	if cards.size() == want_count:
		_ok("%s : %d cartes" % [prefix, want_count])
	else:
		_fail("%s : %d cartes (got %d)" % [prefix, want_count, cards.size()])

	var ids_ok := expected_ids.size() == cards.size()
	var titles_ok := expected_titles.size() == cards.size()
	for i in range(mini(cards.size(), expected_ids.size())):
		var card_i: CardData = cards[i] as CardData
		if card_i == null or card_i.id != str(expected_ids[i]):
			ids_ok = false
		if card_i == null or card_i.name != str(expected_titles[i]):
			titles_ok = false
	if ids_ok:
		_ok("%s : ids dans l'ordre" % prefix)
	else:
		var got_ids: Array = []
		for c in cards:
			got_ids.append((c as CardData).id if c != null else "?")
		_fail("%s : ids dans l'ordre (got %s)" % [prefix, str(got_ids)])
	if titles_ok:
		_ok("%s : titres dans l'ordre" % prefix)
	else:
		_fail("%s : titres dans l'ordre" % prefix)

	var green := 0
	var orange := 0
	var portrait_ok := true
	var badge_ok := true
	var bonus_portrait_ok := true
	var want_bonus_portrait: Dictionary = {
		"repas": "res://assets/cards/bonus_repas.png",
		"gourde": "res://assets/cards/bonus_gourde.png",
	}
	var expect_repas_gourde := expected_ids.has("repas") and expected_ids.has("gourde")
	for card_v in cards:
		var card: CardData = card_v as CardData
		if card == null:
			continue
		if card.type == CardData.CardType.GROUP_ACTION:
			green += 1
		elif card.type == CardData.CardType.BONUS:
			orange += 1
		if card.id in want_bonus_portrait:
			if card.portrait_path != str(want_bonus_portrait[card.id]):
				bonus_portrait_ok = false
			if card.show_plus_badge:
				badge_ok = false
		elif expect_portraits:
			if card.id in ["priere_collective", "veillee", "marche_forcee"]:
				if card.portrait_path == "" or not card.show_plus_badge:
					portrait_ok = false
					badge_ok = false
		else:
			## Hors Église : actions sans portrait / badge gardien.
			if card.portrait_path != "":
				portrait_ok = false
			if card.show_plus_badge:
				badge_ok = false
	if cards.size() == want_count and green + orange == want_count:
		_ok("%s : composition main (%d vertes + %d bonus)" % [prefix, green, orange])
	else:
		_fail("%s : composition main (g=%d o=%d)" % [prefix, green, orange])
	if expect_portraits:
		if portrait_ok and badge_ok:
			_ok("%s : portraits + badge « + » (Église)" % prefix)
		else:
			_fail("%s : portraits + badge « + » (Église)" % prefix)
	else:
		if portrait_ok and badge_ok:
			_ok("%s : actions vertes sans portrait ni badge « + »" % prefix)
		else:
			_fail("%s : actions vertes sans portrait ni badge « + »" % prefix)
	if expect_repas_gourde:
		if bonus_portrait_ok and badge_ok:
			_ok("%s : Repas/Gourde gardent portrait_path (sans badge +)" % prefix)
		else:
			_fail("%s : Repas/Gourde gardent portrait_path (sans badge +)" % prefix)
	else:
		_ok("%s : pas de Repas/Gourde sur ce lieu (attendu)" % prefix)

	## Toutes les cartes : pas de PlusBadge ; CategoryIcon = + blanc (assistants Église) ou icône normale.
	const PLUS_ICON := "res://assets/cards/icon_plus_white.png"
	var hand_nodes: Array[Control] = []
	if hand.has_method("get_card_controls"):
		var got: Variant = hand.call("get_card_controls")
		if got is Array:
			for n in got as Array:
				if n is Control:
					hand_nodes.append(n as Control)
	else:
		for child in hand.get_children():
			if child is Control and (child as Control).has_meta("card"):
				hand_nodes.append(child as Control)
	var face_ok := true
	var bonus_faces_seen := 0
	var faces_checked := 0
	for node in hand_nodes:
		var data: CardData = node.get_meta("card") as CardData
		if data == null:
			continue
		var face: Control = node.find_child("CardFace", true, false) as Control
		if face == null:
			face_ok = false
			continue
		faces_checked += 1
		var plus_badge: Control = face.get_node_or_null("PlusBadge") as Control
		if plus_badge != null:
			face_ok = false
		var cat_icon: TextureRect = face.get_node_or_null("CategoryIcon") as TextureRect
		var want_icon: String = CardData.category_icon_path(data.category)
		if data.show_plus_badge:
			want_icon = PLUS_ICON
		var got_icon: String = ""
		if cat_icon != null and cat_icon.texture != null:
			got_icon = cat_icon.texture.resource_path
		if got_icon != want_icon:
			face_ok = false
		if want_bonus_portrait.has(data.id):
			bonus_faces_seen += 1
			var portrait_art: TextureRect = face.get_node_or_null("PortraitArt") as TextureRect
			var want_path: String = str(want_bonus_portrait[data.id])
			var tex_path: String = ""
			if portrait_art != null and portrait_art.texture != null:
				tex_path = portrait_art.texture.resource_path
			if (
				portrait_art == null
				or not portrait_art.visible
				or tex_path != want_path
			):
				face_ok = false
	var want_bonus_faces: int = 2 if expect_repas_gourde else 0
	var pending_face: Variant = _gs.call("get_pending_group_action") if _gs.has_method("get_pending_group_action") else null
	var pending_counts: bool = (
		pending_face != null
		and expected_ids.has(str(pending_face.id))
		and faces_checked == want_count - 1
	)
	if face_ok and (faces_checked == want_count or pending_counts) and bonus_faces_seen == want_bonus_faces:
		_ok("%s : CardFace main — pas de PlusBadge, CategoryIcon ok, PortraitArt bonus" % prefix)
	else:
		_fail(
			"%s : CardFace main — pas de PlusBadge, CategoryIcon ok, PortraitArt bonus (faces=%d bonus=%d)"
			% [prefix, faces_checked, bonus_faces_seen]
		)

	var launch: Button = loc.get_node_or_null("%LaunchButton") as Button
	if launch == null:
		launch = loc.find_child("LaunchButton", true, false) as Button
	if launch == null:
		_ok("%s : LaunchButton absent" % prefix)
	else:
		_fail("%s : LaunchButton absent" % prefix)

	if int(step) == int(_gs.Step.DOCKS):
		var info: Label = loc.get_node_or_null("%InfoLabel") as Label
		var theme_opt: OptionButton = loc.get_node_or_null("%ThemeOption") as OptionButton
		if info != null and theme_opt != null:
			_ok("%s : InfoLabel + ThemeOption conservés" % prefix)
		else:
			_fail("%s : InfoLabel + ThemeOption conservés" % prefix)

	## Ouverture fiche + navigation ←/→
	var card_nodes: Array[Control] = []
	if hand.has_method("get_card_controls"):
		var got: Variant = hand.call("get_card_controls")
		if got is Array:
			for entry in got as Array:
				if entry is Control:
					card_nodes.append(entry as Control)
	if card_nodes.is_empty() or not hand.has_signal("card_clicked"):
		_fail("%s : clic carte ouvre fiche" % prefix)
	else:
		var c0: Control = card_nodes[0]
		var data0: CardData = c0.get_meta("card") as CardData
		hand.emit_signal("card_clicked", data0, c0.get_global_rect())
		await process_frame
		await process_frame
		var detail: Control = _find_detail(main, loc)
		if detail != null and detail.has_method("finish_open_animation_for_test"):
			detail.call("finish_open_animation_for_test")
		await process_frame
		var open_ok := detail != null and (
			(detail.has_method("is_open") and bool(detail.call("is_open")))
			or detail.visible
		)
		if open_ok:
			_ok("%s : CardDetailPanel ouvert" % prefix)
		else:
			_fail("%s : CardDetailPanel ouvert" % prefix)

		## CardFace fiche détail : pas de PlusBadge ; CategoryIcon cohérent avec show_plus_badge.
		var preview: Control = detail.find_child("CardPreview", true, false) as Control if detail else null
		var detail_face: Control = null
		if preview != null:
			detail_face = preview.find_child("CardFace", true, false) as Control
		var detail_card: CardData = null
		if detail != null and detail.has_method("current_card"):
			detail_card = detail.call("current_card") as CardData
		var detail_face_ok := detail_face != null and detail_card != null
		if detail_face_ok:
			if detail_face.get_node_or_null("PlusBadge") != null:
				detail_face_ok = false
			var d_cat: TextureRect = detail_face.get_node_or_null("CategoryIcon") as TextureRect
			var d_want: String = CardData.category_icon_path(detail_card.category)
			if detail_card.show_plus_badge:
				d_want = PLUS_ICON
			var d_got: String = ""
			if d_cat != null and d_cat.texture != null:
				d_got = d_cat.texture.resource_path
			if d_got != d_want:
				detail_face_ok = false
		if detail_face_ok:
			_ok("%s : CardFace détail — pas de PlusBadge, CategoryIcon ok" % prefix)
		else:
			_fail("%s : CardFace détail — pas de PlusBadge, CategoryIcon ok" % prefix)

		var next_btn: Button = detail.find_child("NextCardButton", true, false) as Button if detail else null
		var prev_btn: Button = detail.find_child("PrevCardButton", true, false) as Button if detail else null
		if next_btn != null and prev_btn != null and next_btn.visible and prev_btn.visible:
			_ok("%s : flèches ←/→ présentes" % prefix)
			next_btn.pressed.emit()
			await process_frame
			await process_frame
			var cur: CardData = null
			if detail.has_method("current_card"):
				cur = detail.call("current_card") as CardData
			var card1: CardData = cards[1] as CardData if cards.size() > 1 else null
			if cur != null and card1 != null and cur.id == card1.id:
				_ok("%s : nav → change de carte" % prefix)
			else:
				_fail("%s : nav → change de carte" % prefix)
			prev_btn.pressed.emit()
			await process_frame
			await process_frame
			if detail.has_method("current_card"):
				cur = detail.call("current_card") as CardData
			var card0: CardData = cards[0] as CardData if cards.size() > 0 else null
			if cur != null and card0 != null and cur.id == card0.id:
				_ok("%s : nav ← revient" % prefix)
			else:
				_fail("%s : nav ← revient" % prefix)
		else:
			_fail("%s : flèches ←/→ présentes" % prefix)

		## Une seule CardDetailPanel sous main (enfant direct).
		var detail_count := 0
		for child in main.get_children():
			if String(child.name) == "CardDetailPanel" and not child.is_queued_for_deletion():
				detail_count += 1
		if detail_count == 1:
			_ok("%s : une seule CardDetailPanel sous main" % prefix)
		else:
			_fail("%s : une seule CardDetailPanel sous main (got %d)" % [prefix, detail_count])

		if detail != null and detail.has_method("close_panel"):
			detail.call("close_panel")
		await process_frame

	## Voyage + resolve_turn avance ; Docks = fin de parcours, pas de carte Voyage.
	if int(step) == int(_gs.Step.DOCKS):
		var docks_hand: Array = LocationDecksScript.build_hand(step)
		var docks_next: String = LocationDecksScript.next_destination_id(step)
		if _find_card(docks_hand, "voyage") == null and docks_next == "":
			_ok("%s : pas de carte Voyage (fin de parcours)" % prefix)
		else:
			_fail(
				"%s : pas de carte Voyage (voyage=%s next=%s)"
				% [prefix, str(_find_card(docks_hand, "voyage") != null), docks_next]
			)
		if int(_gs.get("current_step")) == int(_gs.Step.DOCKS):
			_ok("%s : étape Docks inchangée" % prefix)
		else:
			_fail("%s : étape Docks inchangée (got %s)" % [prefix, str(_gs.get("current_step"))])
	else:
		## used_card_ids / consumed persiste : libérer « voyage » pour chaque lieu testé.
		var group_adv: Variant = _gs.call("get_active_group")
		if group_adv != null:
			group_adv.used_card_ids.erase("voyage")
			group_adv.used_card_ids.erase("fin_du_tour")
			group_adv.group_action_used_this_turn = false
			group_adv.consumed_group_action_id = ""
		## C00015 Salle d'eau : disponible au Tour 4 (pas après combat).
		if int(step) == int(_gs.Step.WATER_CHAMBER):
			_gs.set("turn", 4)
		var leave_id: String = "voyage"
		var leave_label: String = "Voyage"
		if int(step) == int(_gs.Step.CHURCH):
			leave_id = "fin_du_tour"
			leave_label = "Fin du tour"
		elif int(step) == int(_gs.Step.SOUTERRAINS):
			## Voyage générique absent à l'entrée ; C00028 Continuer avance vers les Docks.
			leave_id = "C00028"
			leave_label = "Continue to the Docks"
		var voyage_card: CardData = _find_card(
			LocationDecksScript.build_hand(step), leave_id
		)
		if voyage_card == null:
			_fail("%s : carte %s pour avance" % [prefix, leave_label])
		else:
			var pending_leave: Variant = _gs.call("get_pending_group_action") if _gs.has_method("get_pending_group_action") else null
			var already_leave: bool = pending_leave != null and str(pending_leave.id) == leave_id
			var sel: Dictionary = {"ok": true}
			if not already_leave:
				sel = _gs.call("select_pending_group_action", voyage_card) as Dictionary
			if not bool(sel.get("ok", false)):
				_fail("%s : sélection %s" % [prefix, leave_label])
			else:
				_gs.call("resolve_turn")
				await process_frame
				await process_frame
				var step_after: int = int(_gs.get("current_step"))
				if step_after == int(next_step):
					_ok("%s : %s → étape suivante" % [prefix, leave_label])
				else:
					_fail(
						"%s : %s → étape suivante (got %s want %s)"
						% [prefix, leave_label, str(step_after), str(next_step)]
					)


func _check_empty_location_hand(
	_main: Control, loc: Control, hand: Control, cards: Array, prefix: String
) -> void:
	## Lieu sans set : 0 carte visible, aucun nœud, pas de fiche / Voyage.
	var node_count := 0
	if hand.has_method("get_card_controls"):
		var got: Variant = hand.call("get_card_controls")
		if got is Array:
			node_count = (got as Array).size()
	var deck_count := 0
	if hand.has_method("get_deck_cards"):
		deck_count = (hand.call("get_deck_cards") as Array).size()
	if cards.is_empty() and node_count == 0 and deck_count == 0:
		_ok("%s : main vide (0 carte, 0 nœud)" % prefix)
	else:
		_fail(
			"%s : main vide (cards=%d nodes=%d deck=%d)"
			% [prefix, cards.size(), node_count, deck_count]
		)
	var launch: Button = loc.get_node_or_null("%LaunchButton") as Button
	if launch == null:
		launch = loc.find_child("LaunchButton", true, false) as Button
	if launch == null:
		_ok("%s : LaunchButton absent" % prefix)
	else:
		_fail("%s : LaunchButton absent" % prefix)
	var build: Array = LocationDecksScript.build_hand(_gs.get("current_step"))
	if build.is_empty():
		_ok("%s : build_hand paquet vide" % prefix)
	else:
		_fail("%s : build_hand paquet vide (got %d)" % [prefix, build.size()])


func _check_stairway_hand_vs_church(main: Control) -> void:
	## Escalier : main Page ; Église : main avec ses cartes.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	if _gs.has_method("cancel_pending_group_action"):
		_gs.call("cancel_pending_group_action")
	for _i in range(4):
		await process_frame
	var loc_sw: Control = _find_step_scene(main)
	var hand_sw: Control = null
	if loc_sw != null:
		hand_sw = loc_sw.get_node_or_null("CardHand") as Control
		if hand_sw == null:
			hand_sw = loc_sw.find_child("CardHand", true, false) as Control
	var sw_cards: Array = hand_sw.call("get_cards") as Array if hand_sw and hand_sw.has_method("get_cards") else []
	var pending_sw: Variant = _gs.call("get_pending_group_action") if _gs.has_method("get_pending_group_action") else null
	var sw_visible_or_pending: int = sw_cards.size()
	if pending_sw != null and str(pending_sw.id) == "voyage":
		sw_visible_or_pending += 1
	var sw_build: Array = LocationDecksScript.build_hand(_gs.Step.STAIRWAY)
	if sw_visible_or_pending >= 4 and sw_build.size() >= 4:
		_ok("Escalier : main affichée (Page decks)")
	else:
		_fail(
			"Escalier : main affichée (cards=%d build=%d)"
			% [sw_cards.size(), sw_build.size()]
		)

	_gs.call("set_step", _gs.Step.CHURCH)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	for _j in range(4):
		await process_frame
	var loc_ch: Control = _find_step_scene(main)
	var hand_ch: Control = null
	if loc_ch != null:
		hand_ch = loc_ch.get_node_or_null("CardHand") as Control
		if hand_ch == null:
			hand_ch = loc_ch.find_child("CardHand", true, false) as Control
	var ch_cards: Array = hand_ch.call("get_cards") as Array if hand_ch and hand_ch.has_method("get_cards") else []
	var ch_build: Array = LocationDecksScript.build_hand(_gs.Step.CHURCH)
	if ch_cards.size() >= 5 and ch_build.size() >= 5:
		_ok("Église : main contient ses cartes (%d affichées)" % ch_cards.size())
	else:
		_fail(
			"Église : main contient ses cartes (cards=%d build=%d)"
			% [ch_cards.size(), ch_build.size()]
		)

	## Step inconnu : même règle que lieu sans set.
	var unknown_hand: Array = LocationDecksScript.build_hand(999)
	if unknown_hand.is_empty():
		_ok("step inconnu : build_hand paquet vide")
	else:
		_fail("step inconnu : build_hand paquet vide (got %d)" % unknown_hand.size())


func _check_location_card_effects() -> void:
	## Vertes hors Église (lieux avec set) : effets, plafonds, 1 action de groupe / tour.
	_gs.call("restart_campaign")
	_assert_stairway_hand()
	_assert_water_chamber_effects()
	_assert_docks_effects()


func _prepare_group_for_effects() -> Variant:
	var group: Variant = _gs.call("get_active_group")
	for hero_entry in group.heroes:
		hero_entry.stamina = 40
		hero_entry.max_stamina = 100
		hero_entry.croyance = 10
		hero_entry.cargo_bonus = 0
		hero_entry.recompute_stats()
		hero_entry.max_hp = 100
		hero_entry.hp = 50
	(group.heroes[0] as Object).gold = 30
	group.group_action_used_this_turn = false
	group.bonus_used_this_turn = {}
	group.used_card_ids = {}
	return group


func _find_card(hand: Array, card_id: String) -> CardData:
	for entry in hand:
		var card: CardData = entry as CardData
		if card != null and card.id == card_id:
			return card
	return null


func _check_voyage_card() -> void:
	## Présence, kind DEPLACEMENT, coût 10 %, art destination / repli générique.
	_gs.call("restart_campaign")
	var steps: Array = [
		_gs.Step.CHURCH,
		_gs.Step.STAIRWAY,
		_gs.Step.WATER_CHAMBER,
		_gs.Step.SOUTERRAINS,
		_gs.Step.DOCKS,
	]
	var present_ok := true
	for step in steps:
		var hand: Array = LocationDecksScript.build_hand(step)
		if int(step) == int(_gs.Step.CHURCH):
			var fin: CardData = _find_card(hand, "fin_du_tour")
			if (
				fin == null
				or _find_card(hand, "voyage") != null
				or int(fin.category) != int(CardData.Category.MYSTERE)
				or int(fin.get_action_kind()) != int(CardData.ActionKind.DEPLACEMENT)
				or str(fin.art_path) != "res://assets/cards/card_fin_du_tour.png"
			):
				present_ok = false
				break
			continue
		if int(step) == int(_gs.Step.DOCKS):
			if (
				_find_card(hand, "voyage") != null
				or LocationDecksScript.next_destination_id(step) != ""
			):
				present_ok = false
				break
			continue
		if int(step) == int(_gs.Step.SOUTERRAINS):
			if _find_card(hand, "voyage") != null or _find_card(hand, "C00027") != null:
				present_ok = false
				break
			continue
		var voyage: CardData = _find_card(hand, "voyage")
		if voyage == null:
			present_ok = false
			break
		if int(voyage.category) != int(CardData.Category.TRAVEL):
			present_ok = false
			break
		if int(voyage.get_action_kind()) != int(CardData.ActionKind.DEPLACEMENT):
			present_ok = false
			break
	if present_ok:
		_ok("Voyage (TRAVEL/DEPLACEMENT) hors Église et Docks ; Fin du tour à l'Église")
	else:
		_fail("Voyage (TRAVEL/DEPLACEMENT) hors Église et Docks ; Fin du tour à l'Église")

	var generic: String = LocationDecksScript.TRAVEL_ART_GENERIC
	var unknown_art: String = LocationDecksScript.travel_art_path_for_destination("destination_inconnue")
	if unknown_art == generic:
		_ok("travel_art_path_for_destination : repli générique")
	else:
		_fail("travel_art_path_for_destination : repli générique (got %s)" % unknown_art)

	## Chaque destination connue → travel_<lieu>.png dédié.
	var dest_art_ok := true
	var dest_expected: Dictionary = {
		"church": "res://assets/cards/travel_church.png",
		"stairway": "res://assets/cards/travel_stairway.png",
		"water_chamber": "res://assets/cards/travel_water_chamber.png",
		"souterrains": "res://assets/cards/travel_souterrains.png",
		"docks": "res://assets/cards/travel_docks.png",
	}
	for dest_id in dest_expected.keys():
		var got_path: String = LocationDecksScript.travel_art_path_for_destination(str(dest_id))
		if got_path != str(dest_expected[dest_id]):
			dest_art_ok = false
			break
	if dest_art_ok:
		_ok("travel_art_path_for_destination : travel_<lieu>.png par destination")
	else:
		_fail("travel_art_path_for_destination : travel_<lieu>.png par destination")

	## Voyage à chaque lieu = art de la destination suivante (Docks : pas de Voyage).
	var voyage_by_step: Array = [
		[_gs.Step.WATER_CHAMBER, "res://assets/cards/travel_souterrains.png", "Voyage Salle d'eau : art destination Souterrains"],
	]
	var docks_voyage: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.DOCKS), "voyage"
	)
	if docks_voyage == null and LocationDecksScript.next_destination_id(_gs.Step.DOCKS) == "":
		_ok("Docks : pas de carte Voyage (next_destination_id vide)")
	else:
		_fail("Docks : pas de carte Voyage (next_destination_id vide)")
	var fin_ch: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.CHURCH), "fin_du_tour"
	)
	if fin_ch != null and str(fin_ch.art_path) == "res://assets/cards/card_fin_du_tour.png":
		_ok("Fin du tour Église : art card_fin_du_tour.png")
	else:
		_fail(
			"Fin du tour Église : art card_fin_du_tour.png (got %s)"
			% (fin_ch.art_path if fin_ch else "?")
		)
	for entry in voyage_by_step:
		var step_v: Variant = entry[0]
		var want_art: String = str(entry[1])
		var label: String = str(entry[2])
		var voyage_card: CardData = _find_card(
			LocationDecksScript.build_hand(step_v), "voyage"
		)
		if voyage_card != null and str(voyage_card.art_path) == want_art:
			_ok(label)
		else:
			_fail(
				"%s (got %s want %s)"
				% [label, voyage_card.art_path if voyage_card else "?", want_art]
			)

	## C00027 : absent à l'entrée, présent après C00030, art Docks.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.SOUTERRAINS)
	_gs.set("souterrains_night_active", false)
	var c27_early: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.SOUTERRAINS), "C00027"
	)
	if c27_early == null:
		_ok("C00027 absent à l'entrée des Souterrains")
	else:
		_fail("C00027 absent à l'entrée des Souterrains")
	var group_c27: Variant = _gs.call("get_active_group")
	if group_c27 != null:
		group_c27.used_card_ids["C00030"] = true
	var c27: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.SOUTERRAINS), "C00027"
	)
	if (
		c27 != null
		and int(c27.category) == int(CardData.Category.TRAVEL)
		and int(c27.get_action_kind()) == int(CardData.ActionKind.DEPLACEMENT)
		and str(c27.art_path) == "res://assets/cards/travel_docks.png"
	):
		_ok("C00027 après C00030 : TRAVEL/DEPLACEMENT, art Docks")
	else:
		_fail(
			"C00027 après C00030 : TRAVEL/DEPLACEMENT, art Docks (got %s)"
			% (c27.art_path if c27 else "?")
		)

	var art_stair_dest: String = str(
		LocationDecksScript.make_voyage(
			LocationDecksScript.next_destination_id(_gs.Step.STAIRWAY)
		).art_path
	)
	if art_stair_dest == "res://assets/cards/travel_water_chamber.png":
		_ok("Voyage Escalier (make_voyage) : art destination Salle d'eau")
	else:
		_fail("Voyage Escalier (make_voyage) : art destination Salle d'eau (got %s)" % art_stair_dest)

	## Après changement de lieu, l'art Voyage suit la destination suivante.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.STAIRWAY)
	var art_before: String = ""
	var v_before: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.STAIRWAY), "voyage"
	)
	if v_before != null:
		art_before = str(v_before.art_path)
	_gs.call("set_step", _gs.Step.WATER_CHAMBER)
	var art_after: String = ""
	var v_after: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.WATER_CHAMBER), "voyage"
	)
	if v_after != null:
		art_after = str(v_after.art_path)
	var want_after: String = "res://assets/cards/travel_souterrains.png"
	if (
		art_before == "res://assets/cards/travel_water_chamber.png"
		and art_after == want_after
		and art_before != art_after
	):
		_ok("Voyage après changement de lieu : art destination suivante")
	else:
		_fail(
			"Voyage après changement de lieu : art destination suivante (before=%s after=%s)"
			% [art_before, art_after]
		)

	## Coût 10 % max_stamina, pas d'autre effet, lieu suivant (Église → Escalier).
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.CHURCH)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var group: Variant = _gs.call("get_active_group")
	var original_ids: Array = []
	for h in group.heroes:
		h.stamina = 50
		h.max_stamina = 100
		h.hp = 40
		original_ids.append(str(h.id))
	var voyage_ch: CardData = _find_card(
		LocationDecksScript.build_hand(_gs.Step.CHURCH), "fin_du_tour"
	)
	var step0: int = int(_gs.get("current_step"))
	_gs.call("select_pending_group_action", voyage_ch)
	_gs.call("resolve_turn")
	var stam_ok := true
	var hp_ok := true
	for h2 in group.heroes:
		## Les alliés recrutés à l'arrivée n'ont pas joué ce tour.
		if not original_ids.has(str(h2.id)):
			continue
		## 50 − 10 % de 100 = 40 ; pas de gain d'endurance / PV.
		if int(h2.stamina) != 40:
			stam_ok = false
		if int(h2.hp) != 40:
			hp_ok = false
	var step1: int = int(_gs.get("current_step"))
	var want_next: int = int(_gs.call("next_step_in_order", step0))
	if stam_ok and hp_ok and step1 == want_next:
		_ok("Fin du tour resolve_turn : −10 % stamina, lieu suivant, aucun autre effet")
	else:
		_fail(
			"Fin du tour resolve_turn (stam_ok=%s hp_ok=%s step %d→%d want %d)"
			% [stam_ok, hp_ok, step0, step1, want_next]
		)

	## Docks : fin de parcours — pas de Voyage, lieu inchangé.
	_gs.call("restart_campaign")
	_gs.call("set_step", _gs.Step.DOCKS)
	if _gs.has_method("mark_combat_ended_at_current_location"):
		_gs.call("mark_combat_ended_at_current_location")
	var docks_hand_end: Array = LocationDecksScript.build_hand(_gs.Step.DOCKS)
	var docks0: int = int(_gs.get("current_step"))
	if (
		_find_card(docks_hand_end, "voyage") == null
		and LocationDecksScript.next_destination_id(_gs.Step.DOCKS) == ""
		and docks0 == int(_gs.Step.DOCKS)
	):
		_ok("Docks : pas de Voyage, lieu inchangé")
	else:
		_fail("Docks : pas de Voyage, lieu inchangé")


func _assert_stairway_hand() -> void:
	_gs.call("set_step", _gs.Step.STAIRWAY)
	_gs.call("resolve_turn")
	var hand: Array = LocationDecksScript.build_hand(_gs.Step.STAIRWAY)
	var has_core := (
		_find_card(hand, "fouille_niches") != null
		and _find_card(hand, "B00010") != null
		and _find_card(hand, "C00020") == null
		and _find_card(hand, "C00021") == null
		and _find_card(hand, "voyage") != null
	)
	if has_core:
		_ok("Escalier : build_hand Page (niches, questions, voyage, sans combat)")
	else:
		_fail("Escalier : build_hand Page (niches, questions, voyage, sans combat)")


func _assert_water_chamber_effects() -> void:
	## Cartes provisoires retirées ; C00025 / C00026 = questions sans effet chiffré.
	var hand: Array = LocationDecksScript.build_hand(_gs.Step.WATER_CHAMBER)
	var group: Variant = _prepare_group_for_effects()
	var q: CardData = _find_card(hand, "C00025")
	var r1: Dictionary = _gs.call("activate_card", q) as Dictionary
	if bool(r1.get("ok", false)) and bool(_gs.call("was_card_used", "C00025")):
		_ok("Eau C00025 Question mission : jouable, marquée utilisée")
	else:
		_fail("Eau C00025 Question mission : jouable, marquée utilisée")

	_gs.call("end_turn")
	group = _prepare_group_for_effects()
	hand = LocationDecksScript.build_hand(_gs.Step.WATER_CHAMBER)
	var q2: CardData = _find_card(hand, "C00026")
	var r2: Dictionary = _gs.call("activate_card", q2) as Dictionary
	if bool(r2.get("ok", false)) and bool(_gs.call("was_card_used", "C00026")):
		_ok("Eau C00026 Question Nat : jouable, marquée utilisée")
	else:
		_fail("Eau C00026 Question Nat : jouable, marquée utilisée")

	## Anciennes cartes absentes.
	hand = LocationDecksScript.build_hand(_gs.Step.WATER_CHAMBER)
	var old_gone := (
		_find_card(hand, "inspecter_vannes") == null
		and _find_card(hand, "traverser_bassins") == null
		and _find_card(hand, "collecter_debris") == null
		and _find_card(hand, "repas") == null
		and _find_card(hand, "gourde") == null
	)
	if old_gone:
		_ok("Eau : anciennes cartes provisoires absentes")
	else:
		_fail("Eau : anciennes cartes provisoires absentes")
	## silence unused
	if group == null:
		pass


func _assert_docks_effects() -> void:
	var hand: Array = LocationDecksScript.build_hand(_gs.Step.DOCKS)
	var group: Variant = _prepare_group_for_effects()

	var quais: CardData = _find_card(hand, "reperer_quais")
	var r1: Dictionary = _gs.call("activate_card", quais) as Dictionary
	var stam_ok := bool(r1.get("ok", false))
	for h in group.heroes:
		if int(h.stamina) != 50:
			stam_ok = false
	if stam_ok:
		_ok("Docks Repérer les quais : +10 endurance")
	else:
		_fail("Docks Repérer les quais : +10 endurance")

	_gs.call("end_turn")
	group = _prepare_group_for_effects()
	var gold_before: int = int(group.heroes[0].gold)
	var nego: CardData = _find_card(hand, "negocier_passage")
	var r2: Dictionary = _gs.call("activate_card", nego) as Dictionary
	if bool(r2.get("ok", false)) and int(group.heroes[0].gold) == gold_before + 15:
		_ok("Docks Négocier le passage : +15 or au chef")
	else:
		_fail("Docks Négocier le passage : +15 or au chef")

	_gs.call("end_turn")
	group = _prepare_group_for_effects()
	var charger: CardData = _find_card(hand, "charger_provisions")
	var r3: Dictionary = _gs.call("activate_card", charger) as Dictionary
	var cargo_ok := bool(r3.get("ok", false))
	for h2 in group.heroes:
		if int(h2.cargo_bonus) != 5:
			cargo_ok = false
	if cargo_ok:
		_ok("Docks Charger les provisions : +5 cargo_bonus")
	else:
		_fail("Docks Charger les provisions : +5 cargo_bonus")

	## 2ᵉ GROUP_ACTION refusée le même tour
	var gate: Dictionary = _gs.call("can_activate_card", quais) as Dictionary
	if not bool(gate.get("ok", true)):
		_ok("Docks : 1 GROUP_ACTION / tour")
	else:
		_fail("Docks : 1 GROUP_ACTION / tour")


func _find_step_scene(main: Control) -> Control:
	var step_host: Control = main.get_node_or_null("%StepHost") as Control
	if step_host == null:
		return null
	## Après set_step, l'ancien lieu peut encore être en queue_free : prendre le dernier actif.
	for i in range(step_host.get_child_count() - 1, -1, -1):
		var child: Node = step_host.get_child(i)
		if child is Control and not child.is_queued_for_deletion():
			if child.get_node_or_null("Title") != null or child.find_child("Title", true, false) != null:
				return child as Control
	for i in range(step_host.get_child_count() - 1, -1, -1):
		var child2: Node = step_host.get_child(i)
		if child2 is Control and not child2.is_queued_for_deletion():
			return child2 as Control
	return null


func _find_detail(main: Control, loc: Control) -> Control:
	var detail: Control = main.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = loc.get_node_or_null("CardDetailPanel") as Control
	if detail == null:
		detail = main.find_child("CardDetailPanel", true, false) as Control
	return detail
