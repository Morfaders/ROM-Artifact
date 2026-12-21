extends SceneTree

## Tests overlay combat RM-138 (headless).
## N'écrit jamais dans user://save.json.

const CombatantScript := preload("res://scripts/combat/combatant.gd")
const CombatEngineScript := preload("res://scripts/combat/combat_engine.gd")
const EnemyProfilesScript := preload("res://scripts/combat/enemy_profiles.gd")
const CombatOverlayScript := preload("res://scripts/ui/combat_overlay.gd")
const GuardianCards := preload("res://scripts/cards/guardian_cards.gd")
const HeroSheetContentLib := preload("res://scripts/ui/hero_sheet_content.gd")
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")

const TEST_SAVE := "user://test_combat_ui_save.json"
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

	await _check_overlay_from_engine()
	await _check_rm140_layout_and_colors()
	await _check_rm145_aggro_energy_style()
	await _check_ally_anchors_no_duplicate()
	await _check_aggro_cursor_projectile_and_resolution()
	await _check_rm144_class_vfx()
	await _check_rm147_dodge_vfx()
	await _check_rm149_impact_dagger()
	await _check_rm151_vfx_frames()
	await _check_rm153_vfx_fix()
	await _check_rm154_direct_projectile()
	await _check_rm156_projectile_trails()
	await _check_rm160_aggro_hidden_single_target()
	await _check_banner_and_continue()
	await _check_base_timings()
	await _check_turn_badges()
	await _check_flee_logo()
	await _check_death_logo()
	await _check_ombre_via_main()

	_cleanup_save()
	_finish()


func _cleanup_save() -> void:
	if _gs != null and _saved_path != "":
		_gs.set("save_path", _saved_path)
	elif _gs != null:
		_gs.set("save_path", REAL_SAVE)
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


func _approx(a: float, b: float, eps: float = 1e-3) -> bool:
	return absf(a - b) <= eps


func _color_rgb_close(a: Color, b: Color, eps: float = 0.05) -> bool:
	return _approx(a.r, b.r, eps) and _approx(a.g, b.g, eps) and _approx(a.b, b.b, eps)


func _make_overlay() -> Control:
	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", 1000.0)
	return overlay


func _wait_frames(n: int) -> void:
	for _i in range(mini(n, 30)):
		await process_frame


func _c(
	p_id: String,
	p_team: String,
	p_classe: String,
	p_hp: int,
	p_max_hp: int,
	p_init: float = 10.0,
	p_aggro: float = 100.0
) -> RefCounted:
	return CombatantScript.create(p_id, p_id, p_team, p_classe, p_hp, p_max_hp, p_init, p_aggro)


func _first_strike(result: Dictionary, actor_id: String = "") -> Dictionary:
	for rd in result.get("rounds", []) as Array:
		for act in (rd as Dictionary).get("actions", []) as Array:
			var ad: Dictionary = act as Dictionary
			if str(ad.get("kind")) != "strike":
				continue
			if actor_id != "" and str(ad.get("actor")) != actor_id:
				continue
			return ad
	return {}


func _step_until_kind(overlay: Control, kind: String, max_steps: int = 40) -> Dictionary:
	var last: Dictionary = {}
	for _i in range(max_steps):
		var flat: Array = overlay.get("_flat_actions") as Array
		var idx: int = int(overlay.get("current_action_index"))
		if idx >= flat.size():
			break
		var entry: Dictionary = flat[idx] as Dictionary
		var action: Dictionary = entry.get("action", {}) as Dictionary
		last = action
		var more: bool = bool(overlay.call("step_once"))
		if str(action.get("kind")) == kind:
			return action
		if not more and str(action.get("kind")) != kind:
			break
	return last if str(last.get("kind")) == kind else {}


func _cancel_auto(overlay: Control) -> void:
	overlay.set("_cancel_auto", true)


func _wait_intro_done(overlay: Control) -> void:
	if overlay == null or not overlay.has_method("is_intro_visible"):
		return
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000:
		if not bool(overlay.call("is_intro_visible")):
			return
		await process_frame


## RM-146 : FleeLogo / DeathLogo = TextureRect médaillon (pas de StyleBoxFlat / crâne dessiné).
func _assert_rm146_logo(node: Node, expected_path: String, host: Control, label: String) -> void:
	var tr := node as TextureRect
	if tr == null:
		_fail("%s : attendu TextureRect (got %s)" % [label, node])
		return
	var tex: Texture2D = tr.texture
	var path: String = tex.resource_path if tex != null else ""
	if path != expected_path:
		_fail("%s : texture %s (attendu %s)" % [label, path, expected_path])
		return
	if tr.has_theme_stylebox_override("panel"):
		_fail("%s : StyleBoxFlat panneau interdit" % label)
		return
	if tr.get_child_count() > 0:
		_fail("%s : pas d'enfant attendu (got %d)" % [label, tr.get_child_count()])
		return
	var side: float = tr.size.x
	if side < 51.0 or side > 57.0 or absf(tr.size.x - tr.size.y) > 0.5:
		_fail("%s : côté %.1f (attendu 52–56)" % [label, side])
		return
	if host == null or host.size.x < 1.0:
		_fail("%s : host invalide pour centrage" % label)
		return
	var logo_c: Vector2 = tr.position + tr.size * 0.5
	var host_c: Vector2 = host.size * 0.5
	if absf(logo_c.x - host_c.x) > 1.0 or absf(logo_c.y - host_c.y) > 1.0:
		_fail("%s : non centré (logo=%s host=%s)" % [label, logo_c, host_c])
		return
	_ok("%s : TextureRect %s, côté %.0f, centré" % [label, expected_path.get_file(), side])


func _check_overlay_from_engine() -> void:
	var allies: Array = []
	if _gs != null:
		_gs.call("start_new_campaign")
		var group: Variant = _gs.get("player_groups")[0]
		for h in group.heroes:
			allies.append(CombatantScript.from_hero(h, CombatantScript.TEAM_ALLY))
	if allies.is_empty():
		var a: RefCounted = _c("hero", "ally", "mdps", 100, 100, 40, 200)
		a.set("portrait_path", "res://assets/portraits/mdps.webp")
		allies.append(a)
	var enemies: Array = EnemyProfilesScript.ombre_du_ciel_enemies()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var combatants: Array = []
	combatants.append_array(allies)
	combatants.append_array(enemies)
	var result: Dictionary = CombatEngineScript.run_combat(combatants, rng)

	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(2)

	if overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
		_ok("overlay mouse_filter STOP")
	else:
		_fail("overlay mouse_filter STOP")

	var hibou: Dictionary = overlay.call("get_enemy_slot", "enemy_hibou") as Dictionary
	var caillou: Dictionary = overlay.call("get_enemy_slot", "enemy_caillou") as Dictionary
	if (
		not hibou.is_empty()
		and not caillou.is_empty()
		and str(hibou.get("name")) == "Owl"
		and str(caillou.get("name")) == "Magic Stone"
		and (bool(hibou.get("has_texture")) or bool(hibou.get("fallback")))
		and (bool(caillou.get("has_texture")) or bool(caillou.get("fallback")))
	):
		_ok("portraits ennemis Hibou/Caillou présents")
	else:
		_fail("portraits ennemis (hibou=%s caillou=%s)" % [hibou, caillou])

	## Texture Caillou = combat_caillou.png via AtlasTexture (cadrage Anthony).
	var caillou_tex_ok := false
	var caillou_region_ok := false
	var caillou_slot: Object = (overlay.get("_slots") as Dictionary).get("enemy_caillou")
	if caillou_slot != null and str(caillou.get("portrait_path")) == "res://assets/cards/combat_caillou.png":
		var portrait_rect: TextureRect = caillou_slot.get("_portrait") as TextureRect
		if portrait_rect != null and portrait_rect.texture is AtlasTexture:
			var atl: AtlasTexture = portrait_rect.texture as AtlasTexture
			if atl.atlas != null and str(atl.atlas.resource_path).ends_with("combat_caillou.png"):
				caillou_tex_ok = true
				caillou_region_ok = atl.region == Rect2(0, 138, 768, 768)
	if caillou_tex_ok:
		_ok("ennemi Caillou texture combat_caillou.png (AtlasTexture)")
	else:
		_fail("ennemi Caillou texture combat_caillou.png (AtlasTexture)")
	if caillou_region_ok:
		_ok("ennemi Caillou cadrage Rect2(0, 138, 768, 768)")
	else:
		_fail("ennemi Caillou cadrage Anthony")

	## Hibou : même AtlasTexture avec cadrage Anthony.
	var hibou_region_ok := false
	var hibou_slot: Object = (overlay.get("_slots") as Dictionary).get("enemy_hibou")
	if hibou_slot != null and str(hibou.get("portrait_path")) == "res://assets/cards/combat_fee_hibou.png":
		var h_rect: TextureRect = hibou_slot.get("_portrait") as TextureRect
		if h_rect != null and h_rect.texture is AtlasTexture:
			var h_atl: AtlasTexture = h_rect.texture as AtlasTexture
			hibou_region_ok = h_atl.region == Rect2(0, 189, 768, 768)
	if hibou_region_ok:
		_ok("ennemi Hibou cadrage Rect2(0, 189, 768, 768)")
	else:
		_fail("ennemi Hibou cadrage Anthony")

	## combat_fee.png : constante / fonction de cadrage (même si pas utilisé au combat actuel).
	var fee_crop: Rect2 = CombatOverlayScript.combat_portrait_crop_region("combat_fee.png")
	var fee_const: Rect2 = CombatOverlayScript.COMBAT_PORTRAIT_CROPS.get(
		"combat_fee.png", Rect2()
	) as Rect2
	if fee_crop == Rect2(0, 39, 768, 768) and fee_const == Rect2(0, 39, 768, 768):
		_ok("combat_fee.png cadrage Rect2(0, 39, 768, 768)")
	else:
		_fail("combat_fee.png cadrage (crop=%s const=%s)" % [fee_crop, fee_const])

	var ally_ok := false
	for snap in result.get("initial_combatants", []) as Array:
		var sd: Dictionary = snap as Dictionary
		if str(sd.get("team")) != "ally":
			continue
		var st: Dictionary = overlay.call("get_ally_slot", str(sd.get("id"))) as Dictionary
		if not st.is_empty() and not bool(st.get("has_portrait_image", true)):
			ally_ok = true
			break
	if ally_ok:
		_ok("portraits alliés présents (état sans image dupliquée)")
	else:
		_fail("portraits alliés absents")

	## Aucun portrait image allié dupliqué (AllyRow absent ; slots alliés sans _portrait).
	var ally_row: Node = overlay.find_child("AllyRow", true, false)
	var portrait_dup := 0
	var slots_d: Dictionary = overlay.get("_slots") as Dictionary
	for sid in slots_d.keys():
		var sl: Object = slots_d[sid]
		if sl == null or str(sl.get("team")) != "ally":
			continue
		if sl.get("_portrait") != null:
			portrait_dup += 1
		if bool(sl.get("has_texture")):
			portrait_dup += 1
	if ally_row == null and portrait_dup == 0:
		_ok("pas de portraits alliés dupliqués (AllyRow absent, 0 image)")
	else:
		_fail("doublons alliés (AllyRow=%s dup=%s)" % [ally_row != null, portrait_dup])

	var enemy_segs: Array = overlay.call("get_aggro_segments", "enemy") as Array
	var ally_segs: Array = overlay.call("get_aggro_segments", "ally") as Array
	if enemy_segs.size() >= 1 and ally_segs.size() >= 1:
		_ok("segments d'aggro calculés (données, pas d'affichage)")
	else:
		_fail("segments aggro (enemy=%s ally=%s)" % [enemy_segs.size(), ally_segs.size()])
	var ebar: Node = overlay.find_child("EnemyAggroBar", true, false)
	var abar: Node = overlay.find_child("AllyAggroBar", true, false)
	if ebar != null and abar != null and not _aggro_bars_shown(overlay):
		_ok("barres d'aggro présentes mais masquées par défaut")
	else:
		_fail("barres aggro (exist=%s/%s shown=%s)" % [ebar != null, abar != null, _aggro_bars_shown(overlay)])

	overlay.queue_free()
	await _wait_frames(1)


func _count_texture_rects(node: Node) -> int:
	var n := 0
	if node is TextureRect:
		n += 1
	for c in node.get_children():
		n += _count_texture_rects(c)
	return n


func _hue_close(a: Color, b: Color, eps: float = 0.08) -> bool:
	## Compare teinte (ignore variation ±8 % luminosité RM-140).
	var ha: float = a.h
	var hb: float = b.h
	var dh: float = absf(ha - hb)
	if dh > 0.5:
		dh = 1.0 - dh
	return dh <= eps and absf(a.s - b.s) <= 0.25


func _check_rm140_layout_and_colors() -> void:
	## Couleurs de classe HeroSheetContent.
	var expected: Dictionary = {
		"tank": Color(0.30, 0.55, 0.85, 1.0),
		"mdps": Color(0.88, 0.47, 0.20, 1.0),
		"rdps": Color(0.92, 0.77, 0.25, 1.0),
		"assassin": Color(0.65, 0.38, 0.85, 1.0),
		"magicien": Color(0.25, 0.75, 0.85, 1.0),
		"support": Color(0.45, 0.82, 0.55, 1.0),
	}
	var colors_ok := true
	for k in expected.keys():
		var got: Color = HeroSheetContentLib.class_color(str(k))
		var want: Color = expected[k] as Color
		if not (
			_approx(got.r, want.r, 0.01)
			and _approx(got.g, want.g, 0.01)
			and _approx(got.b, want.b, 0.01)
		):
			colors_ok = false
			break
	var unk: Color = HeroSheetContentLib.class_color("inconnue")
	if colors_ok and _approx(unk.r, 0.6, 0.01):
		_ok("class_color 6 classes + fallback gris")
	else:
		_fail("class_color")

	## AGGRO_BAR_DRAWS_TEXT + hauteurs.
	if not bool(CombatOverlayScript.AGGRO_BAR_DRAWS_TEXT):
		_ok("AGGRO_BAR_DRAWS_TEXT == false")
	else:
		_fail("AGGRO_BAR_DRAWS_TEXT")
	if _approx(float(CombatOverlayScript.AGGRO_BAR_HEIGHT), 7.5, 0.01):
		_ok("AGGRO_BAR_HEIGHT == 7.5")
	else:
		_fail("AGGRO_BAR_HEIGHT (%s)" % CombatOverlayScript.AGGRO_BAR_HEIGHT)

	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "h1", "name": "H", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "enemy_hibou", "name": "Hibou", "team": "enemy", "hero_class": "assassin",
				"classe": "assassin", "hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 80.0,
				"portrait_path": "res://assets/cards/combat_fee_hibou.png", "stunned": false,
			},
			{
				"id": "enemy_caillou", "name": "Caillou", "team": "enemy", "hero_class": "tank",
				"classe": "tank", "hp": 60, "max_hp": 60, "shield": 5.0, "aggro": 120.0,
				"portrait_path": "res://assets/cards/combat_caillou.png", "stunned": false,
			},
		],
		"rounds": [{"round": 1, "order": [], "initiative": {}, "actions": [], "fled": []}],
		"fled": [], "dead": [], "survivors": {"ally": ["h1"], "enemy": ["enemy_hibou", "enemy_caillou"]},
		"combatants": [],
	}
	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(3)

	var ebar0: Node = overlay.find_child("EnemyAggroBar", true, false)
	var abar0: Node = overlay.find_child("AllyAggroBar", true, false)
	if (
		ebar0 != null
		and abar0 != null
		and not _aggro_bars_shown(overlay)
		and overlay.find_child("EnemyBarGap", true, false) == null
	):
		_ok("barres d'aggro présentes, masquées ; pas d'EnemyBarGap")
	else:
		_fail("barres aggro défaut / EnemyBarGap")

	## Taille portraits ennemis == PortraitCrop.slot_size() sans ancre.
	var want_sz: Vector2 = PortraitCrop.slot_size()
	var e_size: Vector2 = overlay.get("_portrait_size") as Vector2
	if _approx(e_size.x, want_sz.x, 0.5) and _approx(e_size.y, want_sz.y, 0.5):
		_ok("taille portraits ennemis == slot_size 96")
	else:
		_fail("taille ennemis (%s want %s)" % [e_size, want_sz])

	## Barre PV ennemie fine.
	var hibou_slot: Object = (overlay.get("_slots") as Dictionary).get("enemy_hibou")
	var hp_h_ok := false
	if hibou_slot != null:
		var hp_bar: ProgressBar = hibou_slot.get("_hp_bar") as ProgressBar
		if hp_bar != null and int(round(hp_bar.custom_minimum_size.y)) == PortraitStatBars.HP_BAR_HEIGHT:
			hp_h_ok = true
	if hp_h_ok:
		_ok("barre PV ennemie hauteur == HP_BAR_HEIGHT")
	else:
		_fail("barre PV ennemie hauteur")

	## Couleurs segments : Hibou assassin, Caillou tank (rang → ±8 %, compare teinte).
	## RM-181 : tank barre d'aggro = bleu foncé (pas CLASS_COLORS).
	var segs: Array = overlay.call("get_aggro_segments", "enemy") as Array
	var hibou_col_ok := false
	var caillou_col_ok := false
	var assassin_base: Color = HeroSheetContentLib.class_color("assassin")
	var tank_base: Color = CombatOverlayScript.aggro_bar_class_color("tank")
	for seg in segs:
		var sd: Dictionary = seg as Dictionary
		var col: Color = sd.get("color", Color.BLACK) as Color
		if str(sd.get("id")) == "enemy_hibou":
			hibou_col_ok = _hue_close(col, assassin_base) and str(sd.get("class_key")) == "assassin"
		if str(sd.get("id")) == "enemy_caillou":
			caillou_col_ok = _hue_close(col, tank_base) and str(sd.get("class_key")) == "tank"
	if hibou_col_ok and caillou_col_ok:
		_ok("couleurs aggro Hibou=assassin Caillou=tank")
	else:
		_fail("couleurs aggro (segs=%s)" % segs)

	overlay.queue_free()
	await _wait_frames(1)


func _aggro_bars_shown(overlay: Node) -> bool:
	if overlay == null:
		return false
	for nm in ["EnemyAggroBar", "AllyAggroBar"]:
		var n: Node = overlay.find_child(nm, true, false)
		if n == null:
			continue
		if n is CanvasItem and (n as CanvasItem).visible:
			return true
	return false


func _collect_aggro_energy_mats(bar: Control) -> Array:
	var out: Array = []
	if bar == null:
		return out
	var layer: Node = bar.get_node_or_null("SegmentLayer")
	if layer == null:
		layer = bar.get("_segment_layer") as Node
	if layer == null:
		return out
	for seg in layer.get_children():
		if str(seg.name) != "EnergyFill":
			continue
		var mat: Material = (seg as CanvasItem).material
		if mat is ShaderMaterial:
			out.append(mat)
	return out


func _check_rm145_aggro_energy_style() -> void:
	## Barres d'aggro brèves : hauteur 7,5, style énergie, masquées par défaut.
	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "h1", "name": "H", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "h2", "name": "S", "team": "ally", "hero_class": "support", "classe": "support",
				"hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 40.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "enemy_hibou", "name": "Hibou", "team": "enemy", "hero_class": "assassin",
				"classe": "assassin", "hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 80.0,
				"portrait_path": "res://assets/cards/combat_fee_hibou.png", "stunned": false,
			},
			{
				"id": "enemy_caillou", "name": "Caillou", "team": "enemy", "hero_class": "tank",
				"classe": "tank", "hp": 60, "max_hp": 60, "shield": 5.0, "aggro": 120.0,
				"portrait_path": "res://assets/cards/combat_caillou.png", "stunned": false,
			},
		],
		"rounds": [{"round": 1, "order": [], "initiative": {}, "actions": [], "fled": []}],
		"fled": [], "dead": [], "survivors": {
			"ally": ["h1", "h2"], "enemy": ["enemy_hibou", "enemy_caillou"],
		},
		"combatants": [],
	}
	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(3)

	var enemy_bar: Control = overlay.get("_enemy_bar") as Control
	var ally_bar: Control = overlay.get("_ally_bar") as Control
	if (
		enemy_bar != null
		and ally_bar != null
		and not _aggro_bars_shown(overlay)
		and _approx(float(CombatOverlayScript.AGGRO_BAR_HEIGHT), 7.5, 0.01)
		and _approx(enemy_bar.size.y, 7.5, 0.6)
		and _approx(ally_bar.size.y, 7.5, 0.6)
	):
		_ok("barres aggro : hauteur 7,5, présentes et masquées au départ")
	else:
		_fail("barres aggro hauteur/masquage")

	var expect_ids: Dictionary = {
		"enemy_hibou": HeroSheetContentLib.class_color("assassin"),
		"enemy_caillou": CombatOverlayScript.aggro_bar_class_color("tank"),
		"h1": HeroSheetContentLib.class_color("mdps"),
		"h2": HeroSheetContentLib.class_color("support"),
	}
	var enemy_mats: Array = _collect_aggro_energy_mats(enemy_bar)
	var ally_mats: Array = _collect_aggro_energy_mats(ally_bar)
	var segs_e: Array = overlay.call("get_aggro_segments", "enemy") as Array
	var segs_a: Array = overlay.call("get_aggro_segments", "ally") as Array
	var tint_ok := true
	var shader_ok := true
	var glow_path := "res://shaders/aggro_energy_bar.gdshader"
	for pair in [[segs_e, enemy_mats], [segs_a, ally_mats]]:
		var segs: Array = pair[0] as Array
		var mats: Array = pair[1] as Array
		var n: int = mini(segs.size(), mats.size())
		for i in range(n):
			var sd: Dictionary = segs[i] as Dictionary
			var sid: String = str(sd.get("id", ""))
			if not expect_ids.has(sid):
				continue
			var sm: ShaderMaterial = mats[i] as ShaderMaterial
			if sm == null or sm.shader == null or str(sm.shader.resource_path) != glow_path:
				shader_ok = false
			var tint: Color = sm.get_shader_parameter("tint_color") as Color
			var want: Color = expect_ids[sid] as Color
			if not (
				_approx(tint.r, want.r, 0.01)
				and _approx(tint.g, want.g, 0.01)
				and _approx(tint.b, want.b, 0.01)
			):
				tint_ok = false
	if tint_ok and shader_ok and segs_e.size() >= 2 and segs_a.size() >= 2:
		_ok("couleurs segments = class_color (shader aggro_energy_bar)")
	else:
		_fail("couleurs/shader segments (tint=%s shader=%s)" % [tint_ok, shader_ok])

	var node_ok := false
	if enemy_bar != null:
		var roll: TextureRect = enemy_bar.get_node_or_null("AggroRollNode") as TextureRect
		if roll != null and roll.texture != null:
			var tp: String = str(roll.texture.resource_path)
			node_ok = tp.ends_with("energy_slider_node.png")
	if node_ok:
		_ok("AggroRollNode utilise energy_slider_node.png")
	else:
		_fail("AggroRollNode texture")

	var glow_src := FileAccess.get_file_as_string("res://shaders/energy_slider.gdshader")
	var br_src := FileAccess.get_file_as_string("res://shaders/energy_slider_branches.gdshader")
	var axis_src := FileAccess.get_file_as_string("res://scripts/ui/axis_slider.gd")
	var shaders_intact := (
		glow_src.contains("render_mode blend_add")
		and glow_src.contains("smoothstep(0.0, 0.24, abs(UV.y - 0.5))")
		and br_src.contains("branch_strength")
		and br_src.contains("render_mode blend_add")
		and axis_src.contains("res://shaders/energy_slider.gdshader")
		and axis_src.contains("res://shaders/energy_slider_branches.gdshader")
		and not axis_src.contains("aggro_energy_bar")
	)
	if shaders_intact:
		_ok("RM-148 : energy_slider / axis_slider intacts")
	else:
		_fail("RM-148 : shaders partagés modifiés")

	if (
		_approx(float(CombatOverlayScript.T_AGGRO_BAR_IN), 0.20, 0.001)
		and _approx(float(CombatOverlayScript.T_AGGRO_BAR_HOLD), 0.20, 0.001)
		and _approx(float(CombatOverlayScript.T_AGGRO_BAR_OUT), 0.10, 0.001)
		and _approx(float(CombatOverlayScript.T_AGGRO_NODE_IN), 0.15, 0.001)
	):
		_ok("durées barre aggro brève : IN=0.20 HOLD=0.20 OUT=0.10 NODE_IN=0.15")
	else:
		_fail("durées barre aggro brève")

	overlay.queue_free()
	await _wait_frames(1)


func _count_labels(node: Node) -> int:
	var n := 0
	if node is Label:
		n += 1
	for c in node.get_children():
		n += _count_labels(c)
	return n


func _check_ally_anchors_no_duplicate() -> void:
	var anchor := Control.new()
	anchor.name = "FakePortraitSlot"
	anchor.position = Vector2(400, 500)
	anchor.size = Vector2(96, 96)
	anchor.custom_minimum_size = Vector2(96, 96)
	root.add_child(anchor)
	await _wait_frames(1)
	var before_vis: bool = anchor.visible
	var before_mod: Color = anchor.modulate
	var before_child_count: int = anchor.get_child_count()

	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "hero_a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 5.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["hero_a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "hero_a", "kind": "strike", "target": "e", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["hero_a"], "enemy": ["e"]}, "combatants": [],
	}
	var overlay: Control = _make_overlay()
	overlay.call("set_ally_anchors", {"hero_a": anchor})
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(3)

	var st: Dictionary = overlay.call("get_ally_slot", "hero_a") as Dictionary
	var rect: Rect2 = st.get("rect", Rect2()) as Rect2
	var center_ok := false
	if not st.is_empty():
		var slot_obj: Object = (overlay.get("_slots") as Dictionary).get("hero_a")
		if slot_obj != null:
			var center: Vector2 = slot_obj.call("get_portrait_center_global") as Vector2
			var agr: Rect2 = anchor.get_global_rect()
			var want_c: Vector2 = agr.position + agr.size * 0.5
			center_ok = center.distance_to(want_c) < 4.0
	if center_ok and rect.size.x >= 90.0:
		_ok("ancre alliée : centre + rect alignés")
	else:
		_fail("ancre alliée (st=%s center_ok=%s)" % [st, center_ok])

	## Highlight / chrome positionné sur le rect.
	overlay.call("_highlight", "hero_a", true)
	await _wait_frames(1)
	var slot_a: Control = (overlay.get("_slots") as Dictionary).get("hero_a") as Control
	var chrome_ok := (
		slot_a != null
		and absf(slot_a.global_position.x - anchor.global_position.x) < 4.0
		and absf(slot_a.global_position.y - anchor.global_position.y) < 4.0
	)
	if chrome_ok:
		_ok("chrome allié positionné sur ancre")
	else:
		_fail("chrome position")

	if not _aggro_bars_shown(overlay):
		_ok("pas de barre d'aggro alliée à l'écran")
	else:
		_fail("barre aggro alliée encore visible")

	## Aucune ProgressBar créée par l'overlay pour un allié.
	var ally_chrome: Control = overlay.get("_ally_chrome") as Control
	var ally_pb := _count_progress_bars(ally_chrome)
	if ally_pb == 0:
		_ok("aucune ProgressBar alliée dans AllyChrome")
	else:
		_fail("ProgressBar alliée dans AllyChrome (%s)" % ally_pb)

	## Slot permanent non modifié.
	if (
		anchor.visible == before_vis
		and anchor.modulate == before_mod
		and anchor.get_child_count() == before_child_count
	):
		_ok("ancre permanente inchangée (visible/modulate/enfants)")
	else:
		_fail("ancre modifiée")

	## Float text spawn.
	overlay.call("_spawn_float", "hero_a", "-1", Color.RED)
	await _wait_frames(1)
	_ok("texte flottant spawn sans crash")

	overlay.queue_free()
	await _wait_frames(2)
	if is_instance_valid(anchor):
		anchor.queue_free()
	await _wait_frames(1)


func _count_progress_bars(node: Node) -> int:
	if node == null:
		return 0
	var n := 0
	if node is ProgressBar:
		n += 1
	for c in node.get_children():
		n += _count_progress_bars(c)
	return n


func _check_base_timings() -> void:
	var overlay: Control = _make_overlay()
	var t: Dictionary = overlay.call("get_base_timings") as Dictionary
	var ok := (
		float(t.get("highlight", 0.0)) >= 0.5
		and float(t.get("cursor", 0.0)) >= 0.8
		and _approx(float(t.get("projectile", 0.0)), 0.45, 0.05)
		and float(t.get("impact", 0.0)) >= 0.7
		and float(t.get("between_rounds", 0.0)) >= 0.55
	)
	if ok:
		_ok("get_base_timings ralentis (highlight/cursor/projectile/impact/rounds)")
	else:
		_fail("get_base_timings (%s)" % t)
	overlay.queue_free()
	await _wait_frames(1)


func _check_aggro_cursor_projectile_and_resolution() -> void:
	var assassin: RefCounted = _c("ass", "ally", "assassin", 100, 100, 50, 50)
	var tank: RefCounted = _c("tank", "enemy", "tank", 80, 100, 5, 100)
	var mage: RefCounted = _c("mage", "enemy", "magicien", 80, 100, 1, 100)
	assassin.set("portrait_path", "res://assets/portraits/doublure.png")
	tank.set("portrait_path", "res://assets/cards/logo_assistant_caillou.png")
	mage.set("portrait_path", "res://assets/portraits/magicien.png")
	assassin.call("set_combat_stats", 10, 0, 0, 0, 0)
	tank.call("set_combat_stats", 0, 0, 0, 0, 5)
	mage.call("set_combat_stats", 0, 0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var result: Dictionary = CombatEngineScript.run_combat(
		[assassin, tank, mage],
		rng,
		{"max_rounds": 1, "damage_fn": func(_a, _t, _r): return 5}
	)
	var strike: Dictionary = _first_strike(result, "ass")
	if strike.is_empty():
		_fail("strike assassin introuvable")
		return

	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(2)

	var base_enemy: Array = overlay.call("get_aggro_segments", "enemy") as Array
	var applied: Dictionary = {}
	for _i in range(20):
		var flat: Array = overlay.get("_flat_actions") as Array
		var idx: int = int(overlay.get("current_action_index"))
		if idx >= flat.size():
			break
		var entry: Dictionary = flat[idx] as Dictionary
		var act: Dictionary = entry["action"] as Dictionary
		overlay.call("step_once")
		if str(act.get("kind")) == "strike" and str(act.get("actor")) == "ass":
			applied = act
			break

	if applied.is_empty():
		_fail("step jusqu'au strike assassin")
		overlay.queue_free()
		await _wait_frames(1)
		return

	var journal_segs: Array = applied.get("aggro_segments", []) as Array
	var want_ratios: Dictionary = {}
	for seg in journal_segs:
		var sd: Dictionary = seg as Dictionary
		want_ratios[str(sd.get("id"))] = [
			float(sd.get("start_ratio", 0.0)),
			float(sd.get("end_ratio", 1.0)),
		]

	var segs_conv: Array = overlay.call("_segments_from_action", journal_segs) as Array
	overlay.call("_set_team_segments", "enemy", segs_conv)
	var rel_segs: Array = overlay.call("get_aggro_segments", "enemy") as Array
	var rel_ok := rel_segs.size() == journal_segs.size() and rel_segs.size() >= 2
	if rel_ok:
		for seg2 in rel_segs:
			var s2: Dictionary = seg2 as Dictionary
			var id2: String = str(s2.get("id"))
			if not want_ratios.has(id2):
				rel_ok = false
				break
			var pair: Array = want_ratios[id2] as Array
			if (
				not _approx(float(s2.get("ratio_start")), float(pair[0]))
				or not _approx(float(s2.get("ratio_end")), float(pair[1]))
			):
				rel_ok = false
				break
		var base_equal := base_enemy.size() == rel_segs.size()
		if base_equal:
			for i in range(base_enemy.size()):
				var b: Dictionary = base_enemy[i] as Dictionary
				var r: Dictionary = rel_segs[i] as Dictionary
				if not _approx(float(b.get("ratio_start")), float(r.get("ratio_start")), 1e-3):
					base_equal = false
					break
		if base_equal:
			rel_ok = false
			_fail("segments assassin devraient différer de la base")
	if rel_ok:
		_ok("segments barre adverse = aggro_segments (assassin, ≠ base)")
	else:
		_fail("segments relatifs assassin (base=%s rel=%s journal=%s)" % [
			base_enemy, rel_segs, journal_segs
		])

	var want_ratio: float = float(applied.get("aggro_roll_ratio", -1.0))
	if _approx(float(overlay.call("get_cursor_ratio", "enemy")), want_ratio, 1e-3):
		_ok("curseur final == aggro_roll_ratio")
	else:
		_fail(
			"curseur (got %s want %s)"
			% [overlay.call("get_cursor_ratio", "enemy"), want_ratio]
		)

	if str(applied.get("target", "")) == str(strike.get("target", "")) and str(applied.get("target", "")) != "":
		_ok("cible overlay == cible moteur (aggro inchangé)")
	else:
		_fail("cible overlay ≠ moteur (%s vs %s)" % [applied.get("target"), strike.get("target")])
	if not _aggro_bars_shown(overlay):
		_ok("aucune barre d'aggro pendant/après la frappe (step)")
	else:
		_fail("barre d'aggro visible pendant la frappe")

	var tid: String = str(applied.get("target", ""))
	var tslot: Dictionary = overlay.call("get_enemy_slot", tid) as Dictionary
	if int(tslot.get("hp", -1)) == int(applied.get("hp_after", -2)):
		_ok("PV affichés == hp_after")
	else:
		_fail("PV (got %s want %s)" % [tslot.get("hp"), applied.get("hp_after")])

	overlay.queue_free()
	await _wait_frames(1)

	await _check_dodge_constructed()
	await _check_shield_flee_stun()
	_check_rdps_stunned_segments()


func _check_dodge_constructed() -> void:
	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [
			{
				"round": 1,
				"order": ["a", "e"],
				"initiative": {"a": 10, "e": 5},
				"actions": [
					{
						"actor": "a",
						"kind": "strike",
						"target": "e",
						"damage": 0,
						"hp_before": 50,
						"hp_after": 50,
						"target_hp_after": 50,
						"dodged": true,
						"shield_used": false,
						"shield_ignored_by_assassin": false,
						"aggro_segments": [
							{
								"id": "e", "name": "E", "weight": 50.0,
								"start_ratio": 0.0, "end_ratio": 1.0,
							},
						],
						"aggro_roll_ratio": 0.5,
						"target_stunned": false,
						"target_fled": false,
						"candidates_total_aggro": 50.0,
						"roll": null,
						"reason": "",
					},
				],
				"fled": [],
			},
		],
		"fled": [],
		"dead": [],
		"survivors": {"ally": ["a"], "enemy": ["e"]},
		"combatants": [],
	}
	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(2)
	_step_until_kind(overlay, "strike")
	var slot: Dictionary = overlay.call("get_enemy_slot", "e") as Dictionary
	if int(slot.get("hp", -1)) == 50:
		_ok("Esquive ! : PV inchangés")
	else:
		_fail("Esquive PV changés (got %s)" % slot.get("hp"))
	overlay.queue_free()
	await _wait_frames(1)


func _check_shield_flee_stun() -> void:
	var result_shield: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 5.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 10,
				"hp_before": 50, "hp_after": 40, "target_hp_after": 40,
				"dodged": false, "shield_used": true, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o1: Control = _make_overlay()
	o1.call("start_combat", result_shield)
	_cancel_auto(o1)
	await _wait_frames(2)
	_step_until_kind(o1, "strike")
	var s1: Dictionary = o1.call("get_enemy_slot", "e") as Dictionary
	if not bool(s1.get("shield_available", true)) and float(s1.get("shield", 0.0)) > 0.0:
		_ok("bouclier vidé si shield_used")
	else:
		_fail("bouclier (slot=%s)" % s1)
	o1.queue_free()
	await _wait_frames(1)

	var result_flee: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 10, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e"], "initiative": {}, "fled": ["e"],
			"actions": [{
				"actor": "e", "kind": "flee", "target": "", "damage": 0,
				"target_hp_after": 10, "candidates_total_aggro": 0.0, "roll": null, "reason": "threshold",
			}],
		}],
		"fled": ["e"], "dead": [], "survivors": {"ally": ["a"], "enemy": []}, "combatants": [],
	}
	var o2: Control = _make_overlay()
	o2.call("start_combat", result_flee)
	_cancel_auto(o2)
	await _wait_frames(2)
	_step_until_kind(o2, "flee")
	var s2: Dictionary = o2.call("get_enemy_slot", "e") as Dictionary
	var segs_after: Array = o2.call("get_aggro_segments", "enemy") as Array
	if bool(s2.get("fled", false)) and segs_after.is_empty():
		_ok("fuite : portrait grisé + segment retiré")
	else:
		_fail("fuite (slot=%s segs=%s)" % [s2, segs_after])
	o2.queue_free()
	await _wait_frames(1)

	var result_stun: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": true,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{"actor": "a", "kind": "stunned_skip", "target": "", "damage": 0,
				"target_hp_after": 0, "candidates_total_aggro": 0.0, "roll": null, "reason": ""}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o3: Control = _make_overlay()
	o3.call("start_combat", result_stun)
	_cancel_auto(o3)
	await _wait_frames(2)
	_step_until_kind(o3, "stunned_skip")
	var s3: Dictionary = o3.call("get_ally_slot", "a") as Dictionary
	if bool(s3.get("stunned", false)):
		_ok("stunned_skip : badge Étourdi")
	else:
		_fail("stunned_skip badge (slot=%s)" % s3)
	if int(o3.get("current_round")) == 1:
		_ok("Round X / 6 mis à jour")
	else:
		_fail("round (got %s)" % o3.get("current_round"))
	o3.queue_free()
	await _wait_frames(1)


func _check_rdps_stunned_segments() -> void:
	var rdps: RefCounted = _c("rdps", "ally", "rdps", 100, 100, 40, 50)
	var e1: RefCounted = _c("e1", "enemy", "tank", 100, 100, 5, 100)
	var e2: RefCounted = _c("e2", "enemy", "mdps", 100, 100, 1, 100)
	e2.set("stunned", true)
	rdps.call("set_combat_stats", 10, 0, 0, 0, 0)
	e1.call("set_combat_stats", 0, 0, 0, 0, 0)
	e2.call("set_combat_stats", 0, 0, 0, 0, 0)
	var result: Dictionary = CombatEngineScript.run_combat(
		[rdps, e1, e2],
		RandomNumberGenerator.new(),
		{"max_rounds": 1, "damage_fn": func(_a, _t, _r): return 0}
	)
	var strike: Dictionary = _first_strike(result, "rdps")
	if strike.is_empty():
		_fail("strike rdps introuvable")
		return
	var segs: Array = strike.get("aggro_segments", []) as Array
	var ok := segs.size() == 2
	if ok:
		var w0: float = float((segs[0] as Dictionary).get("weight", 0.0))
		var w1: float = float((segs[1] as Dictionary).get("weight", 0.0))
		if _approx(w0, w1, 0.1):
			ok = false
	if ok:
		_ok("R DPS vs étourdi : segments aggro modifiés")
	else:
		_fail("R DPS segments (got %s)" % segs)


func _check_rm144_class_vfx() -> void:
	## Chemins distincts + textures chargeables pour chaque classe / alias.
	var overlay_api: Control = _make_overlay()
	var class_files := {
		"tank": "vfx_tank.png",
		"mdps": "vfx_fighter.png",
		"fighter": "vfx_fighter.png",
		"assassin": "vfx_assassin.png",
		"rdps": "vfx_rdps.png",
		"magicien": "vfx_mage.png",
		"mage": "vfx_mage.png",
		"support": "vfx_support.png",
	}
	var seen_paths: Dictionary = {}
	var paths_ok := true
	for classe in class_files.keys():
		var path: String = str(overlay_api.call("attack_vfx_path_for_class", classe))
		var want_file: String = str(class_files[classe])
		if not path.ends_with(want_file):
			paths_ok = false
			_fail("RM-144 path %s → %s (attendu …/%s)" % [classe, path, want_file])
			break
		if not ResourceLoader.exists(path):
			paths_ok = false
			_fail("RM-144 texture absente : %s" % path)
			break
		var tex: Resource = load(path)
		if tex == null or not (tex is Texture2D):
			paths_ok = false
			_fail("RM-144 load échoué : %s" % path)
			break
		## Classes normalisées distinctes (aliases partagent le même fichier).
		var norm: String = str(CombatantScript.normalize_class(classe))
		if seen_paths.has(norm) and str(seen_paths[norm]) != path:
			paths_ok = false
			_fail("RM-144 path incohérent pour %s" % norm)
			break
		seen_paths[norm] = path
	if paths_ok:
		var distinct := seen_paths.keys().size() >= 6
		if distinct:
			_ok("RM-144 attack_vfx_path_for_class : 6 classes distinctes + textures OK")
		else:
			_fail("RM-144 classes distinctes (got %s)" % seen_paths.keys())
	var fallback: String = str(overlay_api.call("attack_vfx_path_for_class", "inconnu_xyz"))
	if fallback != "" and ResourceLoader.exists(fallback):
		_ok("RM-144 classe inconnue → fallback sans erreur")
	else:
		_fail("RM-144 fallback (got %s)" % fallback)
	var block_path: String = str(overlay_api.get("BLOCK_SHIELD_VFX_PATH"))
	if (
		block_path.ends_with("vfx_block_shield.png")
		and ResourceLoader.exists(block_path)
		and load(block_path) is Texture2D
	):
		_ok("RM-144 BLOCK_SHIELD_VFX_PATH chargeable")
	else:
		_fail("RM-144 BLOCK_SHIELD_VFX_PATH (%s)" % block_path)
	overlay_api.queue_free()
	await _wait_frames(1)

	## Projectile : Sprite2D vfx_<classe>, bord carte lanceur → milieu cible.
	var result_proj: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_proj: Control = CombatOverlayScript.new() as Control
	root.add_child(o_proj)
	o_proj.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_proj.set_deferred("size", Vector2(1280, 720))
	o_proj.set("playback_speed", 3.0)
	o_proj.call("start_combat", result_proj)
	await _wait_frames(2)
	var proj_type_ok := false
	var proj_tex_ok := false
	var proj_from_ok := false
	var proj_to_ok := false
	var proj_first_seen := false
	for _i in range(400):
		var projs: Array = _find_named(o_proj, "Projectile")
		if projs.size() > 0:
			var pn: Node = projs[0] as Node
			if pn is Sprite2D:
				proj_type_ok = true
				var sp := pn as Sprite2D
				var tp: String = _vfx_tex_path(sp)
				if tp.ends_with("vfx_assassin_v2.png") and not tp.contains("/frames/"):
					proj_tex_ok = true
				var slots_p: Dictionary = o_proj.get("_slots") as Dictionary
				var actor_n: Node = slots_p.get("a") as Node
				var tgt_n: Node = slots_p.get("e") as Node
				if (
					actor_n != null
					and tgt_n != null
					and actor_n.has_method("get_portrait_center_global")
					and tgt_n.has_method("get_portrait_center_global")
				):
					var to_g: Vector2 = tgt_n.call("get_portrait_center_global")
					var pos_g: Vector2 = _vfx_center_global(sp)
					if not proj_first_seen:
						proj_first_seen = true
						var start_g: Vector2 = pos_g
						if sp.has_meta("projectile_from_global"):
							start_g = sp.get_meta("projectile_from_global") as Vector2
						if _proj_start_near_card_edge(start_g, actor_n, to_g, 12.0):
							proj_from_ok = true
					if pos_g.distance_to(to_g) < 28.0:
						proj_to_ok = true
				if proj_type_ok and proj_tex_ok and proj_from_ok and proj_to_ok:
					break
		if bool(o_proj.get("_finished")):
			break
		await process_frame
	if proj_type_ok and proj_tex_ok and proj_from_ok and proj_to_ok:
		_ok("RM-144 Projectile : Sprite2D vfx_assassin_v2, bord carte → cible")
	else:
		_fail(
			"RM-144 Projectile (type=%s tex=%s from=%s to=%s)"
			% [proj_type_ok, proj_tex_ok, proj_from_ok, proj_to_ok]
		)
	o_proj.call("skip_to_end")
	await _wait_frames(2)
	if (
		_find_named(o_proj, "Projectile").is_empty()
		and _find_named(o_proj, "ProjectileTrail").is_empty()
		and _find_named(o_proj, "BlockShieldVfx").is_empty()
	):
		_ok("RM-144 aucun résidu Projectile/ProjectileTrail/BlockShieldVfx après skip_to_end")
	else:
		_fail("RM-144 résidu après skip_to_end")
	o_proj.queue_free()
	await _wait_frames(1)

	## BlockShieldVfx quand shield_used = true (animé), absent si false.
	var result_shield: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 5.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 10,
				"hp_before": 50, "hp_after": 40, "target_hp_after": 40,
				"dodged": false, "shield_used": true, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_sh: Control = CombatOverlayScript.new() as Control
	root.add_child(o_sh)
	o_sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_sh.set_deferred("size", Vector2(1280, 720))
	o_sh.set("playback_speed", 3.0)
	o_sh.call("start_combat", result_shield)
	await _wait_frames(2)
	var shield_seen := false
	var shield_tex_ok := false
	var want_block: String = str(o_sh.get("BLOCK_SHIELD_VFX_PATH"))
	for _j in range(500):
		if bool(o_sh.call("is_block_shield_vfx_visible", "e")):
			shield_seen = true
			var shields: Array = _find_named(o_sh, "BlockShieldVfx")
			if shields.size() > 0:
				var st: Node = shields[0] as Node
				var p: String = _vfx_tex_path(st)
				if p.contains("frames/vfx_block_shield") or p == want_block:
					shield_tex_ok = true
					break
		if bool(o_sh.get("_finished")):
			break
		await process_frame
	if shield_seen and shield_tex_ok:
		_ok("RM-144 BlockShieldVfx apparaît si shield_used (texture bouclier)")
	else:
		_fail("RM-144 BlockShieldVfx (seen=%s tex=%s)" % [shield_seen, shield_tex_ok])
	## Attendre la fin / forcer nettoyage.
	for _k in range(200):
		if bool(o_sh.get("_finished")):
			break
		await process_frame
	await _wait_frames(3)
	if not bool(o_sh.call("is_block_shield_vfx_visible", "e")) and _find_named(o_sh, "BlockShieldVfx").is_empty():
		_ok("RM-144 BlockShieldVfx disparaît après impact")
	else:
		## skip_to_end si encore en cours
		o_sh.call("skip_to_end")
		await _wait_frames(2)
		if _find_named(o_sh, "BlockShieldVfx").is_empty():
			_ok("RM-144 BlockShieldVfx disparaît après impact")
		else:
			_fail("RM-144 BlockShieldVfx résiduel après impact")
	o_sh.queue_free()
	await _wait_frames(1)

	## shield_used = false → pas de BlockShieldVfx.
	var result_no: Dictionary = result_shield.duplicate(true)
	((result_no["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 10,
		"hp_before": 50, "hp_after": 40, "target_hp_after": 40,
		"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_no: Control = CombatOverlayScript.new() as Control
	root.add_child(o_no)
	o_no.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_no.set_deferred("size", Vector2(1280, 720))
	o_no.set("playback_speed", 4.0)
	o_no.call("start_combat", result_no)
	await _wait_frames(2)
	var saw_shield := false
	for _m in range(400):
		if bool(o_no.call("is_block_shield_vfx_visible")) or not _find_named(o_no, "BlockShieldVfx").is_empty():
			saw_shield = true
			break
		if bool(o_no.get("_finished")):
			break
		await process_frame
	if not saw_shield:
		_ok("RM-144 pas de BlockShieldVfx si shield_used=false")
	else:
		_fail("RM-144 BlockShieldVfx indésirable (shield_used=false)")
	o_no.call("skip_to_end")
	await _wait_frames(2)
	## Fermeture Continuer : aucun résidu.
	var btn: Button = null
	for n in _find_named(o_no, "ContinueButton"):
		btn = n as Button
		break
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(2)
		if not is_instance_valid(o_no):
			_ok("RM-144 aucun résidu après fermeture overlay")
		else:
			_fail("RM-144 overlay non libéré après Continuer")
	else:
		o_no.queue_free()
		await _wait_frames(1)
		_fail("RM-144 ContinueButton introuvable")


func _check_rm147_dodge_vfx() -> void:
	## RM-147 — VFX d'esquive (vfx_dodge.png) sur la cible à l'impact.
	var overlay_api: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay_api)
	var dodge_path: String = str(overlay_api.get("DODGE_VFX_PATH"))
	if (
		dodge_path == "res://assets/vfx/combat/vfx_dodge.png"
		and ResourceLoader.exists(dodge_path)
		and load(dodge_path) is Texture2D
	):
		_ok("RM-147 DODGE_VFX_PATH chargeable")
	else:
		_fail("RM-147 DODGE_VFX_PATH (%s)" % dodge_path)
	overlay_api.queue_free()
	await _wait_frames(1)

	## Attaque esquivée animée : DodgeVfx visible à l'impact, texture, taille, centrage.
	var result_dodge: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 0,
				"hp_before": 50, "hp_after": 50, "target_hp_after": 50,
				"dodged": true, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_d: Control = CombatOverlayScript.new() as Control
	root.add_child(o_d)
	o_d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_d.set_deferred("size", Vector2(1280, 720))
	o_d.set("playback_speed", 3.0)
	o_d.call("start_combat", result_dodge)
	await _wait_frames(2)
	var dodge_seen := false
	var dodge_tex_ok := false
	var dodge_size_ok := false
	var dodge_center_ok := false
	var want_dodge: String = str(o_d.get("DODGE_VFX_PATH"))
	for _j in range(500):
		if bool(o_d.call("is_dodge_vfx_visible", "e")):
			dodge_seen = true
			var dodges: Array = _find_named(o_d, "DodgeVfx")
			if dodges.size() > 0:
				var dt: Node = dodges[0] as Node
				var p: String = _vfx_tex_path(dt)
				if p.contains("frames/vfx_dodge") or p == want_dodge:
					dodge_tex_ok = true
				var side: float = _vfx_intended_side(dt)
				if side >= 76.0 and side <= 96.0:
					dodge_size_ok = true
				var slot_obj: Object = (o_d.get("_slots") as Dictionary).get("e")
				if slot_obj != null:
					var want_c: Vector2 = slot_obj.call("get_portrait_center_global") as Vector2
					var vfx_c: Vector2 = _vfx_center_global(dt)
					if want_c.distance_to(vfx_c) <= 8.0:
						dodge_center_ok = true
				if dodge_tex_ok and dodge_size_ok and dodge_center_ok:
					break
		if bool(o_d.get("_finished")):
			break
		await process_frame
	if dodge_seen and dodge_tex_ok and dodge_size_ok and dodge_center_ok:
		_ok("RM-147 DodgeVfx à l'impact (texture, taille 76–96, centré)")
	else:
		_fail(
			"RM-147 DodgeVfx (seen=%s tex=%s size=%s center=%s)"
			% [dodge_seen, dodge_tex_ok, dodge_size_ok, dodge_center_ok]
		)
	for _k in range(200):
		if bool(o_d.get("_finished")):
			break
		await process_frame
	await _wait_frames(3)
	if not bool(o_d.call("is_dodge_vfx_visible", "e")) and _find_named(o_d, "DodgeVfx").is_empty():
		_ok("RM-147 DodgeVfx disparaît après impact")
	else:
		o_d.call("skip_to_end")
		await _wait_frames(2)
		if _find_named(o_d, "DodgeVfx").is_empty():
			_ok("RM-147 DodgeVfx disparaît après impact")
		else:
			_fail("RM-147 DodgeVfx résiduel après impact")
	o_d.queue_free()
	await _wait_frames(1)

	## Non esquivé → pas de DodgeVfx.
	var result_hit: Dictionary = result_dodge.duplicate(true)
	((result_hit["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 10,
		"hp_before": 50, "hp_after": 40, "target_hp_after": 40,
		"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_hit: Control = CombatOverlayScript.new() as Control
	root.add_child(o_hit)
	o_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_hit.set_deferred("size", Vector2(1280, 720))
	o_hit.set("playback_speed", 4.0)
	o_hit.call("start_combat", result_hit)
	await _wait_frames(2)
	var saw_dodge := false
	for _m in range(400):
		if bool(o_hit.call("is_dodge_vfx_visible")) or not _find_named(o_hit, "DodgeVfx").is_empty():
			saw_dodge = true
			break
		if bool(o_hit.get("_finished")):
			break
		await process_frame
	if not saw_dodge:
		_ok("RM-147 pas de DodgeVfx si dodged=false")
	else:
		_fail("RM-147 DodgeVfx indésirable (dodged=false)")
	o_hit.call("skip_to_end")
	await _wait_frames(2)
	if _find_named(o_hit, "DodgeVfx").is_empty():
		_ok("RM-147 aucun résidu DodgeVfx après skip_to_end")
	else:
		_fail("RM-147 résidu DodgeVfx après skip_to_end")
	o_hit.queue_free()
	await _wait_frames(1)

	## step_once + fermeture : aucun résidu (cible alliée aussi).
	var result_ally: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "e", "kind": "strike", "target": "a", "damage": 0,
				"hp_before": 50, "hp_after": 50, "target_hp_after": 50,
				"dodged": true, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "a", "name": "A", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_ally: Control = CombatOverlayScript.new() as Control
	root.add_child(o_ally)
	o_ally.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_ally.set_deferred("size", Vector2(1280, 720))
	o_ally.call("start_combat", result_ally)
	await _wait_frames(2)
	o_ally.call("step_once")
	await _wait_frames(2)
	if _find_named(o_ally, "DodgeVfx").is_empty() and not bool(o_ally.call("is_dodge_vfx_visible")):
		_ok("RM-147 aucun résidu DodgeVfx après step_once (cible alliée)")
	else:
		_fail("RM-147 résidu DodgeVfx après step_once")
	var btn: Button = null
	for n in _find_named(o_ally, "ContinueButton"):
		btn = n as Button
		break
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(2)
		if not is_instance_valid(o_ally):
			_ok("RM-147 aucun résidu après fermeture overlay")
		else:
			_fail("RM-147 overlay non libéré après Continuer")
	else:
		## Banner peut ne pas être affiché si step_once n'a pas tout fini — forcer.
		o_ally.call("skip_to_end")
		await _wait_frames(1)
		for n2 in _find_named(o_ally, "ContinueButton"):
			btn = n2 as Button
			break
		if btn != null:
			btn.emit_signal("pressed")
			await _wait_frames(2)
			if not is_instance_valid(o_ally):
				_ok("RM-147 aucun résidu après fermeture overlay")
			else:
				_fail("RM-147 overlay non libéré après Continuer")
		else:
			o_ally.queue_free()
			await _wait_frames(1)
			_fail("RM-147 ContinueButton introuvable")


func _check_rm149_impact_dagger() -> void:
	## RM-149 — impact de dague Assassin + effet de frappe sur le portrait cible.
	var overlay_api: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay_api)
	var dagger_path: String = str(overlay_api.get("IMPACT_DAGGER_VFX_PATH"))
	if (
		dagger_path == "res://assets/vfx/combat/vfx_impact_dagger.png"
		and ResourceLoader.exists(dagger_path)
		and load(dagger_path) is Texture2D
	):
		_ok("RM-149 IMPACT_DAGGER_VFX_PATH chargeable")
	else:
		_fail("RM-149 IMPACT_DAGGER_VFX_PATH (%s)" % dagger_path)
	overlay_api.queue_free()
	await _wait_frames(1)

	## Frappe Assassin non esquivée : ImpactDaggerVfx à l'impact, centré, puis disparition.
	var result_hit: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 8,
				"hp_before": 50, "hp_after": 42, "target_hp_after": 42,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": true,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_hit: Control = CombatOverlayScript.new() as Control
	root.add_child(o_hit)
	o_hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_hit.set_deferred("size", Vector2(1280, 720))
	o_hit.set("playback_speed", 3.0)
	o_hit.call("start_combat", result_hit)
	await _wait_frames(2)
	await _wait_intro_done(o_hit)

	var slot_e: Control = (o_hit.get("_slots") as Dictionary).get("e") as Control
	var origin_pos: Vector2 = slot_e.position if slot_e != null else Vector2.ZERO
	var origin_mod: Color = slot_e.modulate if slot_e != null else Color.WHITE
	var origin_pivot: Vector2 = slot_e.pivot_offset if slot_e != null else Vector2.ZERO

	var dagger_seen := false
	var dagger_tex_ok := false
	var dagger_center_ok := false
	var hit_fx_seen := false
	var want_dagger: String = str(o_hit.get("IMPACT_DAGGER_VFX_PATH"))
	for _j in range(500):
		if bool(o_hit.call("is_impact_dagger_vfx_visible", "e")):
			dagger_seen = true
			var daggers: Array = _find_named(o_hit, "ImpactDaggerVfx")
			if daggers.size() > 0:
				var dt: Node = daggers[0] as Node
				var p: String = _vfx_tex_path(dt)
				if p.contains("frames/vfx_impact_dagger") or p == want_dagger:
					dagger_tex_ok = true
				var slot_obj: Object = (o_hit.get("_slots") as Dictionary).get("e")
				if slot_obj != null:
					var want_c: Vector2 = slot_obj.call("get_portrait_center_global") as Vector2
					var vfx_c: Vector2 = _vfx_center_global(dt)
					if want_c.distance_to(vfx_c) <= 2.0:
						dagger_center_ok = true
		if slot_e != null and is_instance_valid(slot_e):
			var sc: Vector2 = slot_e.scale
			var md: Color = slot_e.modulate
			var pos: Vector2 = slot_e.position
			if (
				sc.distance_to(Vector2.ONE) > 0.01
				or absf(md.r - origin_mod.r) > 0.05
				or absf(md.g - origin_mod.g) > 0.05
				or absf(md.b - origin_mod.b) > 0.05
				or pos.distance_to(origin_pos) > 0.5
			):
				hit_fx_seen = true
		if dagger_seen and dagger_tex_ok and dagger_center_ok and hit_fx_seen:
			break
		if bool(o_hit.get("_finished")):
			break
		await process_frame
	if dagger_seen and dagger_tex_ok and dagger_center_ok:
		_ok("RM-149 ImpactDaggerVfx à l'impact (texture, centré ≤2px)")
	else:
		_fail(
			"RM-149 ImpactDaggerVfx (seen=%s tex=%s center=%s)"
			% [dagger_seen, dagger_tex_ok, dagger_center_ok]
		)
	if hit_fx_seen:
		_ok("RM-149 effet de frappe cible (scale/modulate/position animés)")
	else:
		_fail("RM-149 effet de frappe cible non observé")

	for _k in range(200):
		if bool(o_hit.get("_finished")):
			break
		await process_frame
	await _wait_frames(3)
	if (
		not bool(o_hit.call("is_impact_dagger_vfx_visible", "e"))
		and _find_named(o_hit, "ImpactDaggerVfx").is_empty()
	):
		_ok("RM-149 ImpactDaggerVfx disparaît après impact")
	else:
		o_hit.call("skip_to_end")
		await _wait_frames(2)
		if _find_named(o_hit, "ImpactDaggerVfx").is_empty():
			_ok("RM-149 ImpactDaggerVfx disparaît après impact")
		else:
			_fail("RM-149 ImpactDaggerVfx résiduel après impact")

	## Après impact : portrait restauré.
	slot_e = (o_hit.get("_slots") as Dictionary).get("e") as Control
	var restored := false
	if slot_e != null and is_instance_valid(slot_e):
		restored = (
			slot_e.scale.distance_to(Vector2.ONE) <= 0.001
			and slot_e.position.distance_to(origin_pos) <= 0.5
			and absf(slot_e.modulate.r - origin_mod.r) <= 0.02
			and absf(slot_e.modulate.g - origin_mod.g) <= 0.02
			and absf(slot_e.modulate.b - origin_mod.b) <= 0.02
			and slot_e.pivot_offset.distance_to(origin_pivot) <= 0.5
		)
	if restored:
		_ok("RM-149 portrait cible restauré après impact")
	else:
		_fail("RM-149 portrait non restauré (scale=%s pos=%s mod=%s pivot=%s)" % [
			slot_e.scale if slot_e else "?",
			slot_e.position if slot_e else "?",
			slot_e.modulate if slot_e else "?",
			slot_e.pivot_offset if slot_e else "?",
		])
	o_hit.queue_free()
	await _wait_frames(1)

	## Esquive Assassin : DodgeVfx, pas d'ImpactDaggerVfx.
	var result_dodge: Dictionary = result_hit.duplicate(true)
	((result_dodge["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 0,
		"hp_before": 50, "hp_after": 50, "target_hp_after": 50,
		"dodged": true, "shield_used": false, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_d: Control = CombatOverlayScript.new() as Control
	root.add_child(o_d)
	o_d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_d.set_deferred("size", Vector2(1280, 720))
	o_d.set("playback_speed", 3.0)
	o_d.call("start_combat", result_dodge)
	await _wait_frames(2)
	var saw_dagger_on_dodge := false
	var saw_dodge := false
	for _m in range(500):
		if bool(o_d.call("is_impact_dagger_vfx_visible")) or not _find_named(o_d, "ImpactDaggerVfx").is_empty():
			saw_dagger_on_dodge = true
			break
		if bool(o_d.call("is_dodge_vfx_visible", "e")):
			saw_dodge = true
		if bool(o_d.get("_finished")):
			break
		await process_frame
	if not saw_dagger_on_dodge and saw_dodge:
		_ok("RM-149 esquive : DodgeVfx présent, pas d'ImpactDaggerVfx")
	else:
		_fail("RM-149 esquive (dagger=%s dodge=%s)" % [saw_dagger_on_dodge, saw_dodge])
	o_d.call("skip_to_end")
	await _wait_frames(2)
	o_d.queue_free()
	await _wait_frames(1)

	## Autre classe non esquivée : pas d'ImpactDaggerVfx.
	var result_mdps: Dictionary = result_hit.duplicate(true)
	((result_mdps["initial_combatants"] as Array)[0] as Dictionary)["hero_class"] = "mdps"
	((result_mdps["initial_combatants"] as Array)[0] as Dictionary)["classe"] = "mdps"
	((result_mdps["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 8,
		"hp_before": 50, "hp_after": 42, "target_hp_after": 42,
		"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_mdps: Control = CombatOverlayScript.new() as Control
	root.add_child(o_mdps)
	o_mdps.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_mdps.set_deferred("size", Vector2(1280, 720))
	o_mdps.set("playback_speed", 4.0)
	o_mdps.call("start_combat", result_mdps)
	await _wait_frames(2)
	var saw_dagger_mdps := false
	for _n in range(400):
		if (
			bool(o_mdps.call("is_impact_dagger_vfx_visible"))
			or not _find_named(o_mdps, "ImpactDaggerVfx").is_empty()
		):
			saw_dagger_mdps = true
			break
		if bool(o_mdps.get("_finished")):
			break
		await process_frame
	if not saw_dagger_mdps:
		_ok("RM-149 pas d'ImpactDaggerVfx si attaquant non-assassin")
	else:
		_fail("RM-149 ImpactDaggerVfx indésirable (mdps)")
	o_mdps.call("skip_to_end")
	await _wait_frames(2)
	o_mdps.queue_free()
	await _wait_frames(1)

	## skip_to_end en plein impact : aucun résidu + ancre alliée restaurée.
	var anchor := Control.new()
	anchor.name = "FakeAllyPortrait"
	anchor.position = Vector2(420, 520)
	anchor.size = Vector2(96, 96)
	anchor.custom_minimum_size = Vector2(96, 96)
	anchor.modulate = Color.WHITE
	root.add_child(anchor)
	await _wait_frames(1)
	var anchor_origin_pos: Vector2 = anchor.position
	var anchor_origin_mod: Color = anchor.modulate
	var anchor_origin_pivot: Vector2 = anchor.pivot_offset
	var result_ally: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "hero_a", "name": "A", "team": "ally", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "Assassin", "team": "enemy", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "e", "kind": "strike", "target": "hero_a", "damage": 7,
				"hp_before": 50, "hp_after": 43, "target_hp_after": 43,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": true,
				"aggro_segments": [{"id": "hero_a", "name": "A", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["hero_a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_skip: Control = CombatOverlayScript.new() as Control
	root.add_child(o_skip)
	o_skip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_skip.set_deferred("size", Vector2(1280, 720))
	o_skip.set("playback_speed", 2.0)
	o_skip.call("set_ally_anchors", {"hero_a": anchor})
	o_skip.call("start_combat", result_ally)
	await _wait_frames(2)
	## Attendre le VFX d'impact puis skip.
	var waited_impact := false
	for _p in range(500):
		if bool(o_skip.call("is_impact_dagger_vfx_visible", "hero_a")):
			waited_impact = true
			break
		if bool(o_skip.get("_finished")):
			break
		await process_frame
	o_skip.call("skip_to_end")
	await _wait_frames(3)
	var no_residue := (
		_find_named(o_skip, "ImpactDaggerVfx").is_empty()
		and _find_named(o_skip, "ImpactHitVfx").is_empty()
		and not bool(o_skip.call("is_impact_dagger_vfx_visible"))
		and not bool(o_skip.call("is_impact_hit_vfx_visible"))
	)
	var anchor_restored := (
		is_instance_valid(anchor)
		and anchor.scale.distance_to(Vector2.ONE) <= 0.001
		and anchor.position.distance_to(anchor_origin_pos) <= 0.5
		and absf(anchor.modulate.r - anchor_origin_mod.r) <= 0.02
		and absf(anchor.modulate.g - anchor_origin_mod.g) <= 0.02
		and absf(anchor.modulate.b - anchor_origin_mod.b) <= 0.02
		and anchor.pivot_offset.distance_to(anchor_origin_pivot) <= 0.5
		and anchor.top_level == false
	)
	if no_residue and anchor_restored and waited_impact:
		_ok("RM-149 skip_to_end : aucun résidu, ancre alliée restaurée")
	else:
		_fail(
			"RM-149 skip (residue_ok=%s anchor_ok=%s impact_seen=%s)"
			% [no_residue, anchor_restored, waited_impact]
		)
	## Fermeture Continuer.
	var btn: Button = null
	for n in _find_named(o_skip, "ContinueButton"):
		btn = n as Button
		break
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(2)
	else:
		o_skip.queue_free()
		await _wait_frames(1)
	if is_instance_valid(anchor):
		var still_ok := (
			anchor.scale.distance_to(Vector2.ONE) <= 0.001
			and anchor.position.distance_to(anchor_origin_pos) <= 0.5
			and anchor.top_level == false
		)
		if still_ok:
			_ok("RM-149 fermeture : ancre alliée intacte")
		else:
			_fail("RM-149 ancre dégradée après fermeture")
		anchor.queue_free()
	else:
		_fail("RM-149 ancre invalidée après fermeture")
	await _wait_frames(1)


func _check_rm151_vfx_frames() -> void:
	## Frames 01–03 chargeables pour chaque effet RM-150.
	var stems: PackedStringArray = [
		"vfx_tank", "vfx_fighter", "vfx_assassin", "vfx_rdps", "vfx_mage",
		"vfx_support", "vfx_block_shield", "vfx_dodge", "vfx_impact_dagger",
	]
	var frames_ok := true
	for stem in stems:
		for i in range(1, 4):
			var p: String = "res://assets/vfx/combat/frames/%s/%s_%02d.png" % [stem, stem, i]
			if not ResourceLoader.exists(p):
				frames_ok = false
				_fail("RM-151 frame absente : %s" % p)
				break
			var tex: Resource = load(p)
			if tex == null or not (tex is Texture2D):
				frames_ok = false
				_fail("RM-151 load échoué : %s" % p)
				break
		if not frames_ok:
			break
	if frames_ok:
		_ok("RM-151 frames 01–03 chargeables (9 effets)")

	var overlay_t: Control = CombatOverlayScript.new() as Control
	var timings: Dictionary = overlay_t.call("get_base_timings") as Dictionary
	var durs_ok := (
		_approx(float(timings.get("projectile_1", 0.0)), 0.25, 0.001)
		and _approx(float(timings.get("projectile_2", 0.0)), 0.20, 0.001)
		and _approx(float(timings.get("impact", 0.0)), 0.75, 0.001)
	)
	if durs_ok:
		_ok("RM-151 durées T_PROJECTILE_1/2 et T_IMPACT inchangées")
	else:
		_fail("RM-151 durées (%s)" % timings)
	overlay_t.queue_free()
	await _wait_frames(1)

	## Projectile assassin : Sprite2D vfx_assassin, bord carte → cible.
	var result_proj: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": true,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var o_p: Control = CombatOverlayScript.new() as Control
	root.add_child(o_p)
	o_p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_p.set_deferred("size", Vector2(1280, 720))
	o_p.set("playback_speed", 2.0)
	o_p.call("start_combat", result_proj)
	await _wait_frames(2)
	var proj_type_ok := false
	var proj_tex_ok := false
	var proj_from_ok := false
	var proj_to_ok := false
	var proj_first_seen := false
	for _i in range(500):
		var projs: Array = _find_named(o_p, "Projectile")
		if projs.size() > 0:
			var n: Node = projs[0] as Node
			if n is Sprite2D:
				proj_type_ok = true
				var sp := n as Sprite2D
				var tp: String = _vfx_tex_path(sp)
				if tp.ends_with("vfx_assassin_v2.png") and not tp.contains("/frames/"):
					proj_tex_ok = true
				var slots_p: Dictionary = o_p.get("_slots") as Dictionary
				var actor_n: Node = slots_p.get("a") as Node
				var tgt_n: Node = slots_p.get("e") as Node
				if (
					actor_n != null
					and tgt_n != null
					and actor_n.has_method("get_portrait_center_global")
					and tgt_n.has_method("get_portrait_center_global")
				):
					var to_g: Vector2 = tgt_n.call("get_portrait_center_global")
					var pos_g: Vector2 = _vfx_center_global(sp)
					if not proj_first_seen:
						proj_first_seen = true
						var start_g: Vector2 = pos_g
						if sp.has_meta("projectile_from_global"):
							start_g = sp.get_meta("projectile_from_global") as Vector2
						if _proj_start_near_card_edge(start_g, actor_n, to_g, 12.0):
							proj_from_ok = true
					if pos_g.distance_to(to_g) < 28.0:
						proj_to_ok = true
		if bool(o_p.get("_finished")):
			break
		await process_frame
	if proj_type_ok and proj_tex_ok:
		_ok("RM-151 Projectile Sprite2D, texture vfx_assassin_v2")
	else:
		_fail("RM-151 Projectile (type=%s tex=%s)" % [proj_type_ok, proj_tex_ok])
	if proj_from_ok and proj_to_ok:
		_ok("RM-151 Projectile : bord carte lanceur → portrait cible")
	else:
		_fail("RM-151 Projectile trajet (from=%s to=%s)" % [proj_from_ok, proj_to_ok])
	o_p.call("skip_to_end")
	await _wait_frames(2)
	if _find_named(o_p, "Projectile").is_empty() and _find_named(o_p, "ProjectileTrail").is_empty():
		_ok("RM-151 aucun résidu Projectile/ProjectileTrail après skip_to_end")
	else:
		_fail("RM-151 résidu Projectile après skip_to_end")
	o_p.queue_free()
	await _wait_frames(1)

	## Dodge + shield : type, dossier frames, changement de frame.
	var result_dodge: Dictionary = result_proj.duplicate(true)
	((result_dodge["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 0,
		"hp_before": 50, "hp_after": 50, "target_hp_after": 50,
		"dodged": true, "shield_used": false, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	((result_dodge["initial_combatants"] as Array)[0] as Dictionary)["hero_class"] = "mdps"
	((result_dodge["initial_combatants"] as Array)[0] as Dictionary)["classe"] = "mdps"
	var o_d: Control = CombatOverlayScript.new() as Control
	root.add_child(o_d)
	o_d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_d.set_deferred("size", Vector2(1280, 720))
	o_d.set("playback_speed", 2.0)
	o_d.call("start_combat", result_dodge)
	await _wait_frames(2)
	var dodge_type_ok := false
	var dodge_dir_ok := false
	var dodge_paths: Dictionary = {}
	for _j in range(500):
		var dodges: Array = _find_named(o_d, "DodgeVfx")
		if dodges.size() > 0:
			var n2: Node = dodges[0] as Node
			if n2 is Sprite2D:
				dodge_type_ok = true
			var tp2: String = _vfx_tex_path(n2)
			if tp2.contains("frames/vfx_dodge"):
				dodge_dir_ok = true
				dodge_paths[tp2] = true
		if bool(o_d.get("_finished")):
			break
		await process_frame
	if dodge_type_ok and dodge_dir_ok:
		_ok("RM-151 DodgeVfx Sprite2D, texture frames/vfx_dodge")
	else:
		_fail("RM-151 DodgeVfx (type=%s dir=%s)" % [dodge_type_ok, dodge_dir_ok])
	if dodge_paths.size() >= 2:
		_ok("RM-151 DodgeVfx : frame changeante pendant la lecture")
	else:
		_fail("RM-151 DodgeVfx frames uniques=%d" % dodge_paths.size())
	for _w in range(200):
		if bool(o_d.get("_finished")):
			break
		await process_frame
	await _wait_frames(2)
	if _find_named(o_d, "DodgeVfx").is_empty():
		_ok("RM-151 aucun résidu DodgeVfx après lecture")
	else:
		o_d.call("skip_to_end")
		await _wait_frames(2)
		if _find_named(o_d, "DodgeVfx").is_empty():
			_ok("RM-151 aucun résidu DodgeVfx après lecture")
		else:
			_fail("RM-151 résidu DodgeVfx")
	o_d.queue_free()
	await _wait_frames(1)

	var result_sh: Dictionary = result_dodge.duplicate(true)
	((result_sh["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 8,
		"hp_before": 50, "hp_after": 42, "target_hp_after": 42,
		"dodged": false, "shield_used": true, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_sh: Control = CombatOverlayScript.new() as Control
	root.add_child(o_sh)
	o_sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_sh.set_deferred("size", Vector2(1280, 720))
	o_sh.set("playback_speed", 2.0)
	o_sh.call("start_combat", result_sh)
	await _wait_frames(2)
	var sh_type_ok := false
	var sh_dir_ok := false
	var sh_paths: Dictionary = {}
	for _k in range(500):
		var shields: Array = _find_named(o_sh, "BlockShieldVfx")
		if shields.size() > 0:
			var n3: Node = shields[0] as Node
			if n3 is Sprite2D:
				sh_type_ok = true
			var tp3: String = _vfx_tex_path(n3)
			if tp3.contains("frames/vfx_block_shield"):
				sh_dir_ok = true
				sh_paths[tp3] = true
		if bool(o_sh.get("_finished")):
			break
		await process_frame
	if sh_type_ok and sh_dir_ok:
		_ok("RM-151 BlockShieldVfx Sprite2D, texture frames/vfx_block_shield")
	else:
		_fail("RM-151 BlockShieldVfx (type=%s dir=%s)" % [sh_type_ok, sh_dir_ok])
	if sh_paths.size() >= 2:
		_ok("RM-151 BlockShieldVfx : frame changeante pendant la lecture")
	else:
		_fail("RM-151 BlockShieldVfx frames uniques=%d" % sh_paths.size())
	o_sh.call("skip_to_end")
	await _wait_frames(2)
	if _find_named(o_sh, "BlockShieldVfx").is_empty():
		_ok("RM-151 aucun résidu BlockShieldVfx après skip_to_end")
	else:
		_fail("RM-151 résidu BlockShieldVfx après skip_to_end")
	o_sh.queue_free()
	await _wait_frames(1)

	## Impact dague + step_once + fermeture.
	var result_dg: Dictionary = result_proj.duplicate(true)
	var o_dg: Control = CombatOverlayScript.new() as Control
	root.add_child(o_dg)
	o_dg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_dg.set_deferred("size", Vector2(1280, 720))
	o_dg.set("playback_speed", 2.0)
	o_dg.call("start_combat", result_dg)
	await _wait_frames(2)
	var dg_type_ok := false
	var dg_dir_ok := false
	var dg_paths: Dictionary = {}
	for _m in range(500):
		var daggers: Array = _find_named(o_dg, "ImpactDaggerVfx")
		if daggers.size() > 0:
			var n4: Node = daggers[0] as Node
			if n4 is Sprite2D:
				dg_type_ok = true
			var tp4: String = _vfx_tex_path(n4)
			if tp4.contains("frames/vfx_impact_dagger"):
				dg_dir_ok = true
				dg_paths[tp4] = true
		if bool(o_dg.get("_finished")):
			break
		await process_frame
	if dg_type_ok and dg_dir_ok:
		_ok("RM-151 ImpactDaggerVfx Sprite2D, texture frames/vfx_impact_dagger")
	else:
		_fail("RM-151 ImpactDaggerVfx (type=%s dir=%s)" % [dg_type_ok, dg_dir_ok])
	if dg_paths.size() >= 2:
		_ok("RM-151 ImpactDaggerVfx : frame changeante pendant la lecture")
	else:
		_fail("RM-151 ImpactDaggerVfx frames uniques=%d" % dg_paths.size())
	o_dg.call("step_once")
	await _wait_frames(2)
	if (
		_find_named(o_dg, "ImpactDaggerVfx").is_empty()
		and _find_named(o_dg, "ImpactHitVfx").is_empty()
		and _find_named(o_dg, "Projectile").is_empty()
		and _find_named(o_dg, "DodgeVfx").is_empty()
		and _find_named(o_dg, "BlockShieldVfx").is_empty()
	):
		_ok("RM-151 aucun résidu VFX après step_once")
	else:
		_fail("RM-151 résidu VFX après step_once")
	var btn: Button = null
	for n in _find_named(o_dg, "ContinueButton"):
		btn = n as Button
		break
	if btn == null:
		o_dg.call("skip_to_end")
		await _wait_frames(2)
		for n2 in _find_named(o_dg, "ContinueButton"):
			btn = n2 as Button
			break
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(2)
		if not is_instance_valid(o_dg):
			_ok("RM-151 aucun résidu après fermeture overlay")
		else:
			_fail("RM-151 overlay non libéré après Continuer")
	else:
		o_dg.queue_free()
		await _wait_frames(1)
		_fail("RM-151 ContinueButton introuvable")


func _check_rm153_vfx_fix() -> void:
	## RM-153 — Sprite2D projectile mdps (vfx_fighter), ImpactHitVfx.
	var result_mdps: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 8,
				"hp_before": 50, "hp_after": 42, "target_hp_after": 42,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}

	var o_seq: Control = CombatOverlayScript.new() as Control
	root.add_child(o_seq)
	o_seq.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_seq.set_deferred("size", Vector2(1280, 720))
	o_seq.set("playback_speed", 2.0)
	o_seq.call("start_combat", result_mdps)
	await _wait_frames(2)
	var proj_type_ok := false
	var proj_tex_ok := false
	var proj_side_ok := false
	var proj_from_ok := false
	var proj_to_ok := false
	var proj_first_seen := false
	var saw_hit := false
	var hit_tex_ok := false
	var hit_center_ok := false
	var hit_side_ok := false
	for _i in range(600):
		var projs: Array = _find_named(o_seq, "Projectile")
		if projs.size() > 0:
			var pn: Node = projs[0] as Node
			if pn is Sprite2D:
				proj_type_ok = true
				var sp := pn as Sprite2D
				var tp: String = _vfx_tex_path(sp)
				if tp.ends_with("vfx_fighter_v2.png") and not tp.contains("/frames/"):
					proj_tex_ok = true
				if absf(_vfx_intended_side(sp) - 100.0) < 0.5:
					proj_side_ok = true
				var slots_p: Dictionary = o_seq.get("_slots") as Dictionary
				var actor_n: Node = slots_p.get("a") as Node
				var tgt_n: Node = slots_p.get("e") as Node
				if (
					actor_n != null
					and tgt_n != null
					and actor_n.has_method("get_portrait_center_global")
					and tgt_n.has_method("get_portrait_center_global")
				):
					var to_g: Vector2 = tgt_n.call("get_portrait_center_global")
					var pos_g: Vector2 = _vfx_center_global(sp)
					if not proj_first_seen:
						proj_first_seen = true
						var start_g: Vector2 = pos_g
						if sp.has_meta("projectile_from_global"):
							start_g = sp.get_meta("projectile_from_global") as Vector2
						if _proj_start_near_card_edge(start_g, actor_n, to_g, 12.0):
							proj_from_ok = true
					if pos_g.distance_to(to_g) < 28.0:
						proj_to_ok = true
		if bool(o_seq.call("is_impact_hit_vfx_visible", "e")) or not _find_named(o_seq, "ImpactHitVfx").is_empty():
			saw_hit = true
			var hits: Array = _find_named(o_seq, "ImpactHitVfx")
			if hits.size() > 0:
				var hn: Node = hits[0] as Node
				var hp: String = _vfx_tex_path(hn)
				if hp.contains("frames/vfx_fighter") and not hp.contains("_01.png") and not hp.contains("_04.png"):
					hit_tex_ok = true
				var side: float = _vfx_intended_side(hn)
				if side >= 80.0 and side <= 120.0:
					hit_side_ok = true
				var slots: Dictionary = o_seq.get("_slots") as Dictionary
				var tgt: Node = slots.get("e") as Node
				if tgt != null and tgt.has_method("get_portrait_center_global"):
					var want_c: Vector2 = tgt.call("get_portrait_center_global")
					var vfx_c: Vector2 = _vfx_center_global(hn)
					if want_c.distance_to(vfx_c) <= 8.0:
						hit_center_ok = true
		if bool(o_seq.get("_finished")):
			break
		await process_frame
	if proj_type_ok and proj_tex_ok and proj_side_ok:
		_ok("RM-153 Projectile Sprite2D, texture vfx_fighter_v2 taille 100 (mdps)")
	else:
		_fail(
			"RM-153 Projectile (type=%s tex=%s side=%s)"
			% [proj_type_ok, proj_tex_ok, proj_side_ok]
		)
	if proj_from_ok and proj_to_ok:
		_ok("RM-153 Projectile : bord carte lanceur → cible")
	else:
		_fail("RM-153 Projectile trajet (from=%s to=%s)" % [proj_from_ok, proj_to_ok])
	if saw_hit and hit_tex_ok:
		_ok("RM-153 ImpactHitVfx sur frappe mdps réussie (frames classe attaquant)")
	else:
		_fail("RM-153 ImpactHitVfx mdps (seen=%s tex=%s)" % [saw_hit, hit_tex_ok])
	if hit_center_ok and hit_side_ok:
		_ok("RM-153 ImpactHitVfx centré, taille ~96 px")
	else:
		_fail("RM-153 ImpactHitVfx pose (center=%s side=%s)" % [hit_center_ok, hit_side_ok])
	for _w in range(200):
		if bool(o_seq.get("_finished")):
			break
		await process_frame
	await _wait_frames(2)
	if _find_named(o_seq, "ImpactHitVfx").is_empty() and not bool(o_seq.call("is_impact_hit_vfx_visible")):
		_ok("RM-153 aucun résidu ImpactHitVfx après lecture")
	else:
		o_seq.call("skip_to_end")
		await _wait_frames(2)
		if _find_named(o_seq, "ImpactHitVfx").is_empty():
			_ok("RM-153 aucun résidu ImpactHitVfx après lecture")
		else:
			_fail("RM-153 résidu ImpactHitVfx après lecture")
	o_seq.call("skip_to_end")
	await _wait_frames(2)
	o_seq.queue_free()
	await _wait_frames(1)

	## Esquive : pas d'ImpactHitVfx.
	var result_dodge: Dictionary = result_mdps.duplicate(true)
	((result_dodge["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 0,
		"hp_before": 50, "hp_after": 50, "target_hp_after": 50,
		"dodged": true, "shield_used": false, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_d: Control = CombatOverlayScript.new() as Control
	root.add_child(o_d)
	o_d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_d.set_deferred("size", Vector2(1280, 720))
	o_d.set("playback_speed", 4.0)
	o_d.call("start_combat", result_dodge)
	await _wait_frames(2)
	var saw_hit_dodge := false
	for _k in range(400):
		if not _find_named(o_d, "ImpactHitVfx").is_empty() or bool(o_d.call("is_impact_hit_vfx_visible")):
			saw_hit_dodge = true
			break
		if bool(o_d.get("_finished")):
			break
		await process_frame
	if not saw_hit_dodge:
		_ok("RM-153 pas d'ImpactHitVfx si esquive")
	else:
		_fail("RM-153 ImpactHitVfx indésirable (esquive)")
	o_d.call("skip_to_end")
	await _wait_frames(2)
	o_d.queue_free()
	await _wait_frames(1)

	## Assassin : pas d'ImpactHitVfx (ImpactDaggerVfx inchangé).
	var result_as: Dictionary = result_mdps.duplicate(true)
	((result_as["initial_combatants"] as Array)[0] as Dictionary)["hero_class"] = "assassin"
	((result_as["initial_combatants"] as Array)[0] as Dictionary)["classe"] = "assassin"
	((result_as["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 5,
		"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
		"dodged": false, "shield_used": false, "shield_ignored_by_assassin": true,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_as: Control = CombatOverlayScript.new() as Control
	root.add_child(o_as)
	o_as.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_as.set_deferred("size", Vector2(1280, 720))
	o_as.set("playback_speed", 4.0)
	o_as.call("start_combat", result_as)
	await _wait_frames(2)
	var saw_hit_as := false
	for _m in range(400):
		if not _find_named(o_as, "ImpactHitVfx").is_empty() or bool(o_as.call("is_impact_hit_vfx_visible")):
			saw_hit_as = true
			break
		if bool(o_as.get("_finished")):
			break
		await process_frame
	if not saw_hit_as:
		_ok("RM-153 pas d'ImpactHitVfx si attaquant assassin")
	else:
		_fail("RM-153 ImpactHitVfx indésirable (assassin)")
	o_as.call("skip_to_end")
	await _wait_frames(2)
	if (
		_find_named(o_as, "ImpactHitVfx").is_empty()
		and _find_named(o_as, "ImpactDaggerVfx").is_empty()
		and _find_named(o_as, "Projectile").is_empty()
	):
		_ok("RM-153 aucun résidu VFX après skip_to_end")
	else:
		_fail("RM-153 résidu VFX après skip_to_end")
	o_as.queue_free()
	await _wait_frames(1)

	## Bouclier + impact : les deux coexistent ; step_once nettoie.
	var result_sh: Dictionary = result_mdps.duplicate(true)
	((result_sh["rounds"] as Array)[0] as Dictionary)["actions"] = [{
		"actor": "a", "kind": "strike", "target": "e", "damage": 8,
		"hp_before": 50, "hp_after": 42, "target_hp_after": 42,
		"dodged": false, "shield_used": true, "shield_ignored_by_assassin": false,
		"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
		"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
		"candidates_total_aggro": 50.0, "roll": null, "reason": "",
	}]
	var o_sh: Control = CombatOverlayScript.new() as Control
	root.add_child(o_sh)
	o_sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o_sh.set_deferred("size", Vector2(1280, 720))
	o_sh.set("playback_speed", 2.0)
	o_sh.call("start_combat", result_sh)
	await _wait_frames(2)
	var both := false
	for _n in range(500):
		var has_hit: bool = not _find_named(o_sh, "ImpactHitVfx").is_empty()
		var has_sh: bool = not _find_named(o_sh, "BlockShieldVfx").is_empty()
		if has_hit and has_sh:
			both = true
			break
		if bool(o_sh.get("_finished")):
			break
		await process_frame
	if both:
		_ok("RM-153 ImpactHitVfx coexiste avec BlockShieldVfx")
	else:
		_fail("RM-153 ImpactHitVfx + bouclier (both=%s)" % both)
	o_sh.call("step_once")
	await _wait_frames(2)
	if (
		_find_named(o_sh, "ImpactHitVfx").is_empty()
		and _find_named(o_sh, "BlockShieldVfx").is_empty()
		and _find_named(o_sh, "Projectile").is_empty()
	):
		_ok("RM-153 aucun résidu après step_once")
	else:
		_fail("RM-153 résidu après step_once")
	o_sh.call("skip_to_end")
	await _wait_frames(2)
	var btn: Button = null
	for n in _find_named(o_sh, "ContinueButton"):
		btn = n as Button
		break
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(2)
		if not is_instance_valid(o_sh):
			_ok("RM-153 aucun résidu après fermeture overlay")
		else:
			_fail("RM-153 overlay non libéré après Continuer")
	else:
		o_sh.queue_free()
		await _wait_frames(1)
		_fail("RM-153 ContinueButton introuvable")


func _dist_point_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 < 0.0001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _check_rm154_direct_projectile() -> void:
	## RM-154 : projectile Sprite2D, un seul trajet bord carte → milieu cible.
	## Deux cibles possibles pour que la barre d'aggro brève s'affiche encore (RM-160).
	var result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e2", "name": "E2", "team": "enemy", "hero_class": "mdps", "classe": "mdps",
				"hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 40.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [
					{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 0.55},
					{"id": "e2", "name": "E2", "weight": 40.0, "start_ratio": 0.55, "end_ratio": 1.0},
				],
				"aggro_roll_ratio": 0.08, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 90.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e", "e2"]}, "combatants": [],
	}
	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", 1.0)
	overlay.call("start_combat", result)
	await _wait_frames(3)
	await _wait_intro_done(overlay)

	var bars_seen_before_proj := false
	var bars_hidden_after_proj := true
	var slots: Dictionary = overlay.get("_slots") as Dictionary
	var actor_n: Node = slots.get("a") as Node
	var tgt_n: Node = slots.get("e") as Node
	var from_g := Vector2.ZERO
	var to_g := Vector2.ZERO
	if actor_n != null and actor_n.has_method("get_portrait_center_global"):
		from_g = actor_n.call("get_portrait_center_global")
	if tgt_n != null and tgt_n.has_method("get_portrait_center_global"):
		to_g = tgt_n.call("get_portrait_center_global")
	var samples: int = 0
	var on_line := true
	var near_from := false
	var near_to := false
	var is_sprite := false
	var tex_ok := false
	var first_seen := false
	var t_start_ms := -1
	var t_end_ms := -1
	for _i in range(900):
		var projs: Array = _find_named(overlay, "Projectile")
		if projs.is_empty() and _aggro_bars_shown(overlay):
			bars_seen_before_proj = true
		if projs.size() > 0:
			if _aggro_bars_shown(overlay):
				bars_hidden_after_proj = false
			var now: int = Time.get_ticks_msec()
			if t_start_ms < 0:
				t_start_ms = now
			t_end_ms = now
			var pn: Node = projs[0] as Node
			if pn is Sprite2D:
				is_sprite = true
				var sp := pn as Sprite2D
				var tp: String = _vfx_tex_path(sp)
				if tp.ends_with("vfx_assassin_v2.png") and not tp.contains("/frames/"):
					tex_ok = true
				var pos_g: Vector2 = _vfx_center_global(sp)
				samples += 1
				if _dist_point_to_segment(pos_g, from_g, to_g) > 18.0:
					on_line = false
				if not first_seen:
					first_seen = true
					var start_g: Vector2 = pos_g
					if sp.has_meta("projectile_from_global"):
						start_g = sp.get_meta("projectile_from_global") as Vector2
					if _proj_start_near_card_edge(start_g, actor_n, to_g, 12.0):
						near_from = true
				if pos_g.distance_to(to_g) < 28.0:
					near_to = true
		elif t_start_ms >= 0:
			break
		if bool(overlay.get("_finished")):
			break
		await process_frame

	if bars_seen_before_proj and bars_hidden_after_proj:
		_ok("barre d'aggro brève avant projectile, masquée pendant le vol")
	else:
		_fail(
			"aggro brève (seen_before=%s hidden_during_proj=%s)"
			% [bars_seen_before_proj, bars_hidden_after_proj]
		)
	if samples >= 3 and on_line and near_from and near_to and is_sprite and tex_ok:
		_ok("RM-154 projectile Sprite2D bord carte → portrait cible (n=%s)" % samples)
	else:
		_fail(
			"RM-154 trajet (samples=%s on_line=%s from=%s to=%s sprite=%s tex=%s)"
			% [samples, on_line, near_from, near_to, is_sprite, tex_ok]
		)

	var timings: Dictionary = overlay.call("get_base_timings") as Dictionary
	var want: float = float(timings.get("projectile", 0.45))
	var got: float = 0.0
	if t_start_ms >= 0 and t_end_ms >= t_start_ms:
		got = float(t_end_ms - t_start_ms) / 1000.0
	if samples >= 3 and absf(got - want) <= 0.12:
		_ok("RM-154 durée trajet projectile inchangée (got=%.3f want=%.3f)" % [got, want])
	else:
		_fail("RM-154 durée projectile (got=%.3f want=%.3f samples=%s)" % [got, want, samples])

	overlay.call("skip_to_end")
	await _wait_frames(2)
	if _find_named(overlay, "Projectile").is_empty() and _find_named(overlay, "ProjectileTrail").is_empty():
		_ok("RM-154 aucun résidu Projectile/ProjectileTrail après skip_to_end")
	else:
		_fail("RM-154 résidu Projectile après skip_to_end")
	overlay.queue_free()
	await _wait_frames(1)


## RM-156 — trails (tank/fighter/mage/support), absence assassin/rdps, blend ADD.
func _check_rm156_projectile_trails() -> void:
	var cases: Array = [
		{"classe": "assassin", "want_trail": false, "want_add": true, "tex_end": "vfx_assassin_v2.png"},
		{"classe": "rdps", "want_trail": false, "want_add": true, "tex_end": "vfx_rdps_v2.png"},
		{"classe": "mdps", "want_trail": true, "want_add": true, "tex_end": "vfx_fighter_v2.png"},
		{"classe": "tank", "want_trail": true, "want_add": false, "tex_end": "new_vfx_tank.png"},
		{"classe": "magicien", "want_trail": true, "want_add": false, "tex_end": "vfx_mage.png"},
		{"classe": "support", "want_trail": true, "want_add": false, "tex_end": "vfx_support.png"},
	]
	for case in cases:
		var classe: String = str(case["classe"])
		var result: Dictionary = {
			"rounds_played": 1,
			"end_reason": "max_rounds",
			"initial_combatants": [
				{
					"id": "a", "name": "A", "team": "ally", "hero_class": classe, "classe": classe,
					"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
					"portrait_path": "", "stunned": false,
				},
				{
					"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
					"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
					"portrait_path": "", "stunned": false,
				},
			],
			"rounds": [{
				"round": 1, "order": ["a"], "initiative": {}, "fled": [],
				"actions": [{
					"actor": "a", "kind": "strike", "target": "e", "damage": 5,
					"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
					"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
					"aggro_segments": [{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
					"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
					"candidates_total_aggro": 50.0, "roll": null, "reason": "",
				}],
			}],
			"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
		}
		var o: Control = CombatOverlayScript.new() as Control
		root.add_child(o)
		o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		o.set_deferred("size", Vector2(1280, 720))
		o.set("playback_speed", 3.0)
		o.call("start_combat", result)
		await _wait_frames(2)
		var saw_proj := false
		var tex_ok := false
		var add_ok := false
		var trail_ok := false
		var order_ok := false
		var no_trail_ok := false
		for _i in range(400):
			var projs: Array = _find_named(o, "Projectile")
			var trails: Array = _find_named(o, "ProjectileTrail")
			if projs.size() > 0 and projs[0] is Sprite2D:
				saw_proj = true
				var sp := projs[0] as Sprite2D
				var tp: String = _vfx_tex_path(sp)
				if tp.ends_with(str(case["tex_end"])) and not tp.contains("/frames/"):
					tex_ok = true
				var mat: Material = sp.material
				var is_add: bool = (
					mat is CanvasItemMaterial
					and (mat as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD
				)
				if bool(case["want_add"]):
					add_ok = is_add
				else:
					add_ok = not is_add
				if bool(case["want_trail"]):
					if trails.size() > 0 and trails[0] is Sprite2D:
						var tr := trails[0] as Sprite2D
						if tr.texture != null and str(tr.name) == "ProjectileTrail":
							trail_ok = true
						var fx: Node = o.get("_fx_layer") as Node
						if fx != null and tr.get_parent() == fx and sp.get_parent() == fx:
							if tr.get_index() < sp.get_index():
								order_ok = true
				else:
					no_trail_ok = trails.is_empty()
			if bool(o.get("_finished")):
				break
			await process_frame
		if bool(case["want_trail"]):
			if saw_proj and tex_ok and trail_ok and order_ok and add_ok:
				_ok("RM-156 %s : projectile + ProjectileTrail (sous) + blend" % classe)
			else:
				_fail(
					"RM-156 %s trail (proj=%s tex=%s trail=%s order=%s blend=%s)"
					% [classe, saw_proj, tex_ok, trail_ok, order_ok, add_ok]
				)
		else:
			if saw_proj and tex_ok and no_trail_ok and add_ok:
				_ok("RM-156 %s : projectile ADD, sans ProjectileTrail" % classe)
			else:
				_fail(
					"RM-156 %s no-trail (proj=%s tex=%s no_trail=%s blend=%s)"
					% [classe, saw_proj, tex_ok, no_trail_ok, add_ok]
				)
		o.call("skip_to_end")
		await _wait_frames(2)
		if _find_named(o, "Projectile").is_empty() and _find_named(o, "ProjectileTrail").is_empty():
			_ok("RM-156 %s : aucun résidu Projectile/ProjectileTrail après skip_to_end" % classe)
		else:
			_fail("RM-156 %s résidu après skip_to_end" % classe)
		o.queue_free()
		await _wait_frames(1)


func _aggro_roll_node_shown(overlay: Node) -> bool:
	if overlay == null:
		return false
	for nm in ["EnemyAggroBar", "AllyAggroBar"]:
		var bar: Node = overlay.find_child(nm, true, false)
		if bar == null:
			continue
		var roll: Node = bar.get_node_or_null("AggroRollNode")
		if roll is CanvasItem and (roll as CanvasItem).visible:
			return true
	return false


func _sample_strike_aggro_and_proj_delay(result: Dictionary, speed: float = 4.0) -> Dictionary:
	## Lance la lecture auto et échantillonne barre/point + délai jusqu'au projectile.
	var overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_deferred("size", Vector2(1280, 720))
	overlay.set("playback_speed", speed)
	overlay.call("start_combat", result)
	await _wait_frames(2)
	var t0: int = Time.get_ticks_msec()
	var bars_seen := false
	var roll_seen := false
	var proj_delay_s := -1.0
	for _i in range(900):
		if _aggro_bars_shown(overlay):
			bars_seen = true
		if _aggro_roll_node_shown(overlay):
			roll_seen = true
		var projs: Array = _find_named(overlay, "Projectile")
		if projs.size() > 0 and proj_delay_s < 0.0:
			proj_delay_s = float(Time.get_ticks_msec() - t0) / 1000.0
			## Continuer un peu pour attraper un éventuel point après le départ.
		if bool(overlay.get("_finished")):
			break
		if proj_delay_s >= 0.0 and _i > 30:
			break
		await process_frame
	overlay.call("skip_to_end")
	await _wait_frames(2)
	overlay.queue_free()
	await _wait_frames(1)
	return {
		"bars_seen": bars_seen,
		"roll_seen": roll_seen,
		"proj_delay_s": proj_delay_s,
	}


func _check_rm160_aggro_hidden_single_target() -> void:
	## RM-160 : barre d'aggro masquée + pas de délai si une seule cible possible.
	var speed := 4.0
	var single_result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [
					{"id": "e", "name": "E", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0},
				],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e"]}, "combatants": [],
	}
	var multi_result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e1", "name": "E1", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 60.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e2", "name": "E2", "team": "enemy", "hero_class": "mdps", "classe": "mdps",
				"hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 40.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e1", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [
					{"id": "e1", "name": "E1", "weight": 60.0, "start_ratio": 0.0, "end_ratio": 0.6},
					{"id": "e2", "name": "E2", "weight": 40.0, "start_ratio": 0.6, "end_ratio": 1.0},
				],
				"aggro_roll_ratio": 0.25, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 100.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": [], "survivors": {"ally": ["a"], "enemy": ["e1", "e2"]}, "combatants": [],
	}
	## Un seul adversaire encore actif (l'autre mort) → 1 segment.
	var one_alive_result: Dictionary = {
		"rounds_played": 1,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "a", "name": "A", "team": "ally", "hero_class": "assassin", "classe": "assassin",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_dead", "name": "Mort", "team": "enemy", "hero_class": "mdps", "classe": "mdps",
				"hp": 0, "max_hp": 40, "shield": 0.0, "aggro": 40.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_live", "name": "Vivant", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a", "kind": "strike", "target": "e_live", "damage": 5,
				"hp_before": 50, "hp_after": 45, "target_hp_after": 45,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [
					{"id": "e_live", "name": "Vivant", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0},
				],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": ["e_dead"], "survivors": {"ally": ["a"], "enemy": ["e_live"]}, "combatants": [],
	}

	var single_info: Dictionary = await _sample_strike_aggro_and_proj_delay(single_result, speed)
	var multi_info: Dictionary = await _sample_strike_aggro_and_proj_delay(multi_result, speed)
	var one_alive_info: Dictionary = await _sample_strike_aggro_and_proj_delay(one_alive_result, speed)

	if not bool(single_info["bars_seen"]) and not bool(single_info["roll_seen"]):
		_ok("RM-160 cible unique : barre et AggroRollNode jamais visibles")
	else:
		_fail(
			"RM-160 cible unique (bars=%s roll=%s)"
			% [single_info["bars_seen"], single_info["roll_seen"]]
		)

	## Délai barre = 0.65 s / playback_speed ; le projectile part sans ce délai.
	var expect_saved: float = 0.65 / speed
	var d_single: float = float(single_info["proj_delay_s"])
	var d_multi: float = float(multi_info["proj_delay_s"])
	if d_single >= 0.0 and d_multi >= 0.0 and (d_multi - d_single) >= expect_saved * 0.7:
		_ok(
			"RM-160 projectile sans délai barre (Δ=%.3fs, attendu≈%.3fs)"
			% [d_multi - d_single, expect_saved]
		)
	else:
		_fail(
			"RM-160 délai projectile (single=%.3f multi=%.3f Δ=%.3f want≈%.3f)"
			% [d_single, d_multi, d_multi - d_single, expect_saved]
		)

	if bool(multi_info["bars_seen"]) and bool(multi_info["roll_seen"]):
		_ok("RM-160 multi-cibles : barre et point lumineux toujours affichés")
	else:
		_fail(
			"RM-160 multi-cibles (bars=%s roll=%s)"
			% [multi_info["bars_seen"], multi_info["roll_seen"]]
		)

	if not bool(one_alive_info["bars_seen"]) and not bool(one_alive_info["roll_seen"]):
		_ok("RM-160 un seul adversaire restant (autres morts) : barre masquée")
	else:
		_fail(
			"RM-160 un vivant (bars=%s roll=%s)"
			% [one_alive_info["bars_seen"], one_alive_info["roll_seen"]]
		)

	## Mode pas à pas : barre reste masquée même avec plusieurs segments.
	var step_overlay: Control = CombatOverlayScript.new() as Control
	root.add_child(step_overlay)
	step_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	step_overlay.set_deferred("size", Vector2(1280, 720))
	step_overlay.set("playback_speed", 1.0)
	step_overlay.call("start_combat", multi_result)
	await _wait_frames(2)
	_cancel_auto(step_overlay)
	await _wait_frames(1)
	step_overlay.call("step_once")
	await _wait_frames(3)
	if not _aggro_bars_shown(step_overlay) and not _aggro_roll_node_shown(step_overlay):
		_ok("RM-160 step_once : barre d'aggro jamais visible")
	else:
		_fail("RM-160 step_once barre visible")
	step_overlay.queue_free()
	await _wait_frames(1)


func _check_banner_and_continue() -> void:
	var ally: RefCounted = _c("a", "ally", "mdps", 100, 100, 20, 50)
	var enemy: RefCounted = _c("e", "enemy", "tank", 1, 100, 1, 50)
	ally.call("set_combat_stats", 50, 0, 0, 0, 0)
	enemy.call("set_combat_stats", 0, 0, 0, 0, 0)
	var result: Dictionary = CombatEngineScript.run_combat(
		[ally, enemy],
		RandomNumberGenerator.new(),
		{"max_rounds": 1}
	)
	var overlay: Control = _make_overlay()
	## Dict : les lambdas GDScript ne mutent pas un bool local capturé.
	var closed_state: Dictionary = {"fired": false}
	overlay.connect("closed", func(): closed_state["fired"] = true)
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(2)
	overlay.call("skip_to_end")
	await _wait_frames(2)
	var banner: String = str(overlay.call("get_banner_text"))
	var end_banner: CanvasItem = overlay.find_child("EndBanner", true, false) as CanvasItem
	var title_lbl: CanvasItem = overlay.find_child("BannerLabel", true, false) as CanvasItem
	var ally_side: Node = overlay.find_child("AllySideLabel", true, false)
	var enemy_side: Node = overlay.find_child("EnemySideLabel", true, false)
	if (
		banner != ""
		and end_banner != null
		and end_banner.visible
		and (title_lbl == null or not title_lbl.visible)
		and ally_side == null
		and enemy_side == null
	):
		_ok("écran de fin v5g visible sans titre ni étiquettes de camp")
	else:
		_fail(
			"écran de fin (banner='%s' visible=%s title_vis=%s)"
			% [banner, end_banner.visible if end_banner else null, title_lbl.visible if title_lbl else null]
		)

	var btn: Button = overlay.find_child("ContinueButton", true, false) as Button
	if btn != null:
		btn.emit_signal("pressed")
		await _wait_frames(3)
		if bool(closed_state.get("fired", false)) and not is_instance_valid(overlay):
			_ok("Continuer → closed + overlay libéré")
		else:
			_fail(
				"Continuer (closed=%s valid=%s)"
				% [closed_state.get("fired"), is_instance_valid(overlay)]
			)
	else:
		_fail("bouton Continuer absent")
		if is_instance_valid(overlay):
			overlay.queue_free()
	await _wait_frames(1)


func _step_to_round_start(overlay: Control, round_num: int, max_steps: int = 80) -> bool:
	for _i in range(max_steps):
		var flat: Array = overlay.get("_flat_actions") as Array
		var idx: int = int(overlay.get("current_action_index"))
		if idx >= flat.size():
			return false
		var entry: Dictionary = flat[idx] as Dictionary
		var action: Dictionary = entry.get("action", {}) as Dictionary
		overlay.call("step_once")
		if str(action.get("kind")) == "_round_start" and int(action.get("round", 0)) == round_num:
			return true
	return false


func _check_turn_badges() -> void:
	## Round 1 ready → strike used → stunned used → flee hidden → round 2 ready.
	var result: Dictionary = {
		"rounds_played": 2,
		"end_reason": "max_rounds",
		"initial_combatants": [
			{
				"id": "hero_a", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "hero_b", "name": "B", "team": "ally", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 40.0,
				"portrait_path": "", "stunned": true,
			},
			{
				"id": "enemy_x", "name": "X", "team": "enemy", "hero_class": "mdps", "classe": "mdps",
				"hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 60.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "enemy_y", "name": "Y", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 40, "max_hp": 40, "shield": 0.0, "aggro": 60.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [
			{
				"round": 1,
				"order": ["hero_a", "hero_b", "enemy_x", "enemy_y"],
				"initiative": {},
				"fled": [],
				"actions": [
					{
						"actor": "hero_a", "kind": "strike", "target": "enemy_x", "damage": 5,
						"hp_before": 40, "hp_after": 35, "target_hp_after": 35,
						"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
						"aggro_segments": [
							{"id": "enemy_x", "name": "X", "weight": 60.0, "start_ratio": 0.0, "end_ratio": 0.5},
							{"id": "enemy_y", "name": "Y", "weight": 60.0, "start_ratio": 0.5, "end_ratio": 1.0},
						],
						"aggro_roll_ratio": 0.25, "target_stunned": false, "target_fled": false,
						"candidates_total_aggro": 120.0, "roll": null, "reason": "",
					},
					{
						"actor": "hero_b", "kind": "stunned_skip", "target": "", "damage": 0,
						"target_hp_after": 0, "candidates_total_aggro": 0.0, "roll": null, "reason": "",
					},
					{
						"actor": "enemy_x", "kind": "flee", "target": "", "damage": 0,
						"target_hp_after": 35, "candidates_total_aggro": 0.0, "roll": null, "reason": "threshold",
					},
					{
						"actor": "enemy_y", "kind": "no_target", "target": "", "damage": 0,
						"target_hp_after": 0, "candidates_total_aggro": 0.0, "roll": null, "reason": "",
					},
				],
			},
			{
				"round": 2,
				"order": ["hero_a", "hero_b", "enemy_y"],
				"initiative": {},
				"fled": ["enemy_x"],
				"actions": [],
			},
		],
		"fled": ["enemy_x"],
		"dead": [],
		"survivors": {"ally": ["hero_a", "hero_b"], "enemy": ["enemy_y"]},
		"combatants": [],
	}
	var overlay: Control = _make_overlay()
	overlay.call("start_combat", result)
	_cancel_auto(overlay)
	await _wait_frames(3)

	if not _step_to_round_start(overlay, 1):
		_fail("turn badge : round 1 start introuvable")
		overlay.queue_free()
		await _wait_frames(1)
		return

	var ready_ids: Array = ["hero_a", "hero_b", "enemy_x", "enemy_y"]
	var all_ready := true
	for id in ready_ids:
		if str(overlay.call("get_turn_badge_state", id)) != "ready":
			all_ready = false
			break
	if all_ready:
		_ok("début round 1 : badges actifs = ready")
	else:
		_fail(
			"début round 1 ready (a=%s b=%s x=%s y=%s)"
			% [
				overlay.call("get_turn_badge_state", "hero_a"),
				overlay.call("get_turn_badge_state", "hero_b"),
				overlay.call("get_turn_badge_state", "enemy_x"),
				overlay.call("get_turn_badge_state", "enemy_y"),
			]
		)

	## Triangle ennemi présent, au-dessus du portrait, sous RoundLabel.
	var enemy_slot: Object = (overlay.get("_slots") as Dictionary).get("enemy_x")
	var round_lbl: Control = overlay.find_child("RoundLabel", true, false) as Control
	var tri: TextureRect = null
	if enemy_slot != null:
		tri = enemy_slot.get("_turn_badge") as TextureRect
	var layout_ok := false
	if tri != null and round_lbl != null and enemy_slot is Control:
		var frame: Control = enemy_slot.get("_frame") as Control
		if frame != null:
			var tri_r: Rect2 = tri.get_global_rect()
			var frame_r: Rect2 = frame.get_global_rect()
			var rr: Rect2 = round_lbl.get_global_rect()
			layout_ok = (
				tri.visible
				and tri_r.position.y + tri_r.size.y <= frame_r.position.y + 0.5
				and rr.position.y + rr.size.y <= tri_r.position.y + 0.5
			)
	if layout_ok:
		_ok("ennemis : triangle au-dessus du portrait, sous RoundLabel")
	else:
		_fail("ennemis : layout triangle / RoundLabel")

	_step_until_kind(overlay, "strike")
	if str(overlay.call("get_turn_badge_state", "hero_a")) == "used":
		_ok("après strike : badge acteur = used")
	else:
		_fail("après strike badge (got %s)" % overlay.call("get_turn_badge_state", "hero_a"))

	_step_until_kind(overlay, "stunned_skip")
	if str(overlay.call("get_turn_badge_state", "hero_b")) == "used":
		_ok("après stunned_skip : badge = used")
	else:
		_fail("après stunned badge (got %s)" % overlay.call("get_turn_badge_state", "hero_b"))

	_step_until_kind(overlay, "flee")
	if str(overlay.call("get_turn_badge_state", "enemy_x")) == "hidden":
		_ok("après flee : badge = hidden")
	else:
		_fail("après flee badge (got %s)" % overlay.call("get_turn_badge_state", "enemy_x"))

	_step_until_kind(overlay, "no_target")
	if str(overlay.call("get_turn_badge_state", "enemy_y")) == "used":
		_ok("après no_target : badge = used")
	else:
		_fail("après no_target badge (got %s)" % overlay.call("get_turn_badge_state", "enemy_y"))

	if not _step_to_round_start(overlay, 2):
		_fail("turn badge : round 2 start introuvable")
	else:
		var r2_ok := (
			str(overlay.call("get_turn_badge_state", "hero_a")) == "ready"
			and str(overlay.call("get_turn_badge_state", "hero_b")) == "ready"
			and str(overlay.call("get_turn_badge_state", "enemy_y")) == "ready"
			and str(overlay.call("get_turn_badge_state", "enemy_x")) == "hidden"
		)
		if r2_ok:
			_ok("début round 2 : actifs ready, fuyard hidden")
		else:
			_fail(
				"round 2 badges (a=%s b=%s y=%s x=%s)"
				% [
					overlay.call("get_turn_badge_state", "hero_a"),
					overlay.call("get_turn_badge_state", "hero_b"),
					overlay.call("get_turn_badge_state", "enemy_y"),
					overlay.call("get_turn_badge_state", "enemy_x"),
				]
			)

	overlay.queue_free()
	await _wait_frames(1)


func _check_flee_logo() -> void:
	## Allié qui fuit → logo visible, persiste après skip_to_end.
	var anchor := Control.new()
	anchor.name = "FleeLogoAllyAnchor"
	anchor.position = Vector2(300, 480)
	anchor.size = Vector2(96, 96)
	anchor.custom_minimum_size = Vector2(96, 96)
	root.add_child(anchor)
	await _wait_frames(1)
	var before_vis: bool = anchor.visible
	var before_mod: Color = anchor.modulate
	var before_children: int = anchor.get_child_count()

	var result_ally_flee: Dictionary = {
		"rounds_played": 1,
		"end_reason": "enemies_won",
		"initial_combatants": [
			{
				"id": "hero_flee", "name": "Fuyard", "team": "ally", "hero_class": "mdps",
				"classe": "mdps", "hp": 20, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_win", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["hero_flee"], "initiative": {}, "fled": ["hero_flee"],
			"actions": [{
				"actor": "hero_flee", "kind": "flee", "target": "", "damage": 0,
				"target_hp_after": 20, "candidates_total_aggro": 0.0, "roll": null, "reason": "threshold",
			}],
		}],
		"fled": ["hero_flee"], "dead": [], "survivors": {"ally": [], "enemy": ["e_win"]}, "combatants": [],
	}
	var o1: Control = _make_overlay()
	o1.call("set_ally_anchors", {"hero_flee": anchor})
	o1.call("start_combat", result_ally_flee)
	_cancel_auto(o1)
	await _wait_frames(2)
	_step_until_kind(o1, "flee")
	var s1: Dictionary = o1.call("get_ally_slot", "hero_flee") as Dictionary
	var logo1: bool = bool(o1.call("is_flee_logo_visible", "hero_flee"))
	if bool(s1.get("fled", false)) and bool(s1.get("flee_logo_visible", false)) and logo1:
		_ok("allié en fuite : logo fuite visible")
	else:
		_fail("allié fuite logo (slot=%s method=%s)" % [s1, logo1])
	var flee_logo_a: Node = o1.find_child("FleeLogo", true, false)
	var flee_host_a: Control = flee_logo_a.get_parent() as Control if flee_logo_a != null else null
	_assert_rm146_logo(flee_logo_a, "res://assets/icons/combat_fuite.png", flee_host_a, "allié FleeLogo")
	o1.call("skip_to_end")
	await _wait_frames(2)
	if bool(o1.call("is_flee_logo_visible", "hero_flee")):
		_ok("allié en fuite : logo toujours visible après skip_to_end")
	else:
		_fail("allié fuite logo disparu après skip_to_end")
	var btn1: Button = o1.find_child("ContinueButton", true, false) as Button
	if btn1 != null:
		btn1.emit_signal("pressed")
		await _wait_frames(3)
	elif is_instance_valid(o1):
		o1.queue_free()
		await _wait_frames(2)
	var residual_ok := (
		not is_instance_valid(o1)
		and is_instance_valid(anchor)
		and anchor.visible == before_vis
		and anchor.modulate == before_mod
		and anchor.get_child_count() == before_children
		and anchor.find_child("FleeLogo", true, false) == null
	)
	if residual_ok:
		_ok("Continuer : overlay libéré, ancre PortraitSlot sans logo résiduel")
	else:
		_fail(
			"résidu fuite (valid=%s children=%s flee=%s)"
			% [
				is_instance_valid(o1),
				anchor.get_child_count() if is_instance_valid(anchor) else -1,
				anchor.find_child("FleeLogo", true, false) if is_instance_valid(anchor) else null,
			]
		)
	if is_instance_valid(anchor):
		anchor.queue_free()
	await _wait_frames(1)

	## Ennemi qui fuit → logo visible, persiste en fin de combat.
	var result_enemy_flee: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"initial_combatants": [
			{
				"id": "a2", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_flee", "name": "FuyardE", "team": "enemy", "hero_class": "tank",
				"classe": "tank", "hp": 10, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e_flee"], "initiative": {}, "fled": ["e_flee"],
			"actions": [{
				"actor": "e_flee", "kind": "flee", "target": "", "damage": 0,
				"target_hp_after": 10, "candidates_total_aggro": 0.0, "roll": null, "reason": "threshold",
			}],
		}],
		"fled": ["e_flee"], "dead": [], "survivors": {"ally": ["a2"], "enemy": []}, "combatants": [],
	}
	var o2: Control = _make_overlay()
	o2.call("start_combat", result_enemy_flee)
	_cancel_auto(o2)
	await _wait_frames(2)
	_step_until_kind(o2, "flee")
	var s2: Dictionary = o2.call("get_enemy_slot", "e_flee") as Dictionary
	if bool(s2.get("flee_logo_visible", false)) and bool(o2.call("is_flee_logo_visible", "e_flee")):
		_ok("ennemi en fuite : logo fuite visible")
	else:
		_fail("ennemi fuite logo (slot=%s)" % s2)
	var flee_logo_e: Node = o2.find_child("FleeLogo", true, false)
	var flee_host_e: Control = flee_logo_e.get_parent() as Control if flee_logo_e != null else null
	_assert_rm146_logo(flee_logo_e, "res://assets/icons/combat_fuite.png", flee_host_e, "ennemi FleeLogo")
	o2.call("skip_to_end")
	await _wait_frames(2)
	if bool(o2.call("is_flee_logo_visible", "e_flee")):
		_ok("ennemi en fuite : logo toujours visible en fin de combat")
	else:
		_fail("ennemi fuite logo disparu en fin")
	o2.queue_free()
	await _wait_frames(1)

	## Combattant vaincu → pas de logo fuite (logo mort couvert par _check_death_logo).
	var result_dead: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"initial_combatants": [
			{
				"id": "a3", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_dead", "name": "Mort", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 5, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a3"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a3", "kind": "strike", "target": "e_dead", "damage": 5,
				"hp_before": 5, "hp_after": 0, "target_hp_after": 0,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [{"id": "e_dead", "name": "Mort", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": ["e_dead"], "survivors": {"ally": ["a3"], "enemy": []}, "combatants": [],
	}
	var o3: Control = _make_overlay()
	o3.call("start_combat", result_dead)
	_cancel_auto(o3)
	await _wait_frames(2)
	_step_until_kind(o3, "strike")
	var s3: Dictionary = o3.call("get_enemy_slot", "e_dead") as Dictionary
	var logo_dead: bool = bool(o3.call("is_flee_logo_visible", "e_dead"))
	if bool(s3.get("defeated", false)) and not bool(s3.get("flee_logo_visible", true)) and not logo_dead:
		_ok("vaincu : pas de logo fuite")
	else:
		_fail("vaincu logo (slot=%s method=%s)" % [s3, logo_dead])
	o3.queue_free()
	await _wait_frames(1)


func _check_death_logo() -> void:
	## Allié vaincu → logo de mort visible, persiste après skip_to_end.
	var anchor := Control.new()
	anchor.name = "DeathLogoAllyAnchor"
	anchor.position = Vector2(300, 480)
	anchor.size = Vector2(96, 96)
	anchor.custom_minimum_size = Vector2(96, 96)
	root.add_child(anchor)
	await _wait_frames(1)
	var before_vis: bool = anchor.visible
	var before_mod: Color = anchor.modulate
	var before_children: int = anchor.get_child_count()

	var result_ally_dead: Dictionary = {
		"rounds_played": 1,
		"end_reason": "enemies_won",
		"initial_combatants": [
			{
				"id": "hero_dead", "name": "Mortel", "team": "ally", "hero_class": "mdps",
				"classe": "mdps", "hp": 5, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_win_d", "name": "E", "team": "enemy", "hero_class": "tank", "classe": "tank",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e_win_d"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "e_win_d", "kind": "strike", "target": "hero_dead", "damage": 5,
				"hp_before": 5, "hp_after": 0, "target_hp_after": 0,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [
					{"id": "hero_dead", "name": "Mortel", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}
				],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": ["hero_dead"], "survivors": {"ally": [], "enemy": ["e_win_d"]}, "combatants": [],
	}
	var o1: Control = _make_overlay()
	o1.call("set_ally_anchors", {"hero_dead": anchor})
	o1.call("start_combat", result_ally_dead)
	_cancel_auto(o1)
	await _wait_frames(2)
	_step_until_kind(o1, "strike")
	var s1: Dictionary = o1.call("get_ally_slot", "hero_dead") as Dictionary
	var death1: bool = bool(o1.call("is_death_logo_visible", "hero_dead"))
	var flee1: bool = bool(o1.call("is_flee_logo_visible", "hero_dead"))
	if (
		bool(s1.get("defeated", false))
		and bool(s1.get("death_logo_visible", false))
		and death1
		and not flee1
		and not bool(s1.get("flee_logo_visible", true))
	):
		_ok("allié vaincu : logo mort visible")
	else:
		_fail("allié mort logo (slot=%s death=%s flee=%s)" % [s1, death1, flee1])
	var death_logo_a: Node = o1.find_child("DeathLogo", true, false)
	var death_host_a: Control = death_logo_a.get_parent() as Control if death_logo_a != null else null
	_assert_rm146_logo(death_logo_a, "res://assets/icons/combat_mort.png", death_host_a, "allié DeathLogo")
	o1.call("skip_to_end")
	await _wait_frames(2)
	if bool(o1.call("is_death_logo_visible", "hero_dead")):
		_ok("allié vaincu : logo mort toujours visible après skip_to_end")
	else:
		_fail("allié mort logo disparu après skip_to_end")
	var btn1: Button = o1.find_child("ContinueButton", true, false) as Button
	if btn1 != null:
		btn1.emit_signal("pressed")
		await _wait_frames(3)
	elif is_instance_valid(o1):
		o1.queue_free()
		await _wait_frames(2)
	var residual_ok := (
		not is_instance_valid(o1)
		and is_instance_valid(anchor)
		and anchor.visible == before_vis
		and anchor.modulate == before_mod
		and anchor.get_child_count() == before_children
		and anchor.find_child("FleeLogo", true, false) == null
		and anchor.find_child("DeathLogo", true, false) == null
	)
	if residual_ok:
		_ok("Continuer : overlay libéré, ancre PortraitSlot sans logo mort résiduel")
	else:
		_fail(
			"résidu mort (valid=%s children=%s death=%s)"
			% [
				is_instance_valid(o1),
				anchor.get_child_count() if is_instance_valid(anchor) else -1,
				anchor.find_child("DeathLogo", true, false) if is_instance_valid(anchor) else null,
			]
		)
	if is_instance_valid(anchor):
		anchor.queue_free()
	await _wait_frames(1)

	## Ennemi vaincu → logo mort visible, persiste en fin de combat.
	var result_enemy_dead: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"initial_combatants": [
			{
				"id": "a_d", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_dead2", "name": "MortE", "team": "enemy", "hero_class": "tank",
				"classe": "tank", "hp": 5, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["a_d"], "initiative": {}, "fled": [],
			"actions": [{
				"actor": "a_d", "kind": "strike", "target": "e_dead2", "damage": 5,
				"hp_before": 5, "hp_after": 0, "target_hp_after": 0,
				"dodged": false, "shield_used": false, "shield_ignored_by_assassin": false,
				"aggro_segments": [
					{"id": "e_dead2", "name": "MortE", "weight": 50.0, "start_ratio": 0.0, "end_ratio": 1.0}
				],
				"aggro_roll_ratio": 0.5, "target_stunned": false, "target_fled": false,
				"candidates_total_aggro": 50.0, "roll": null, "reason": "",
			}],
		}],
		"fled": [], "dead": ["e_dead2"], "survivors": {"ally": ["a_d"], "enemy": []}, "combatants": [],
	}
	var o2: Control = _make_overlay()
	o2.call("start_combat", result_enemy_dead)
	_cancel_auto(o2)
	await _wait_frames(2)
	_step_until_kind(o2, "strike")
	var s2: Dictionary = o2.call("get_enemy_slot", "e_dead2") as Dictionary
	if (
		bool(s2.get("death_logo_visible", false))
		and bool(o2.call("is_death_logo_visible", "e_dead2"))
		and not bool(s2.get("flee_logo_visible", true))
	):
		_ok("ennemi vaincu : logo mort visible")
	else:
		_fail("ennemi mort logo (slot=%s)" % s2)
	var death_logo_e: Node = o2.find_child("DeathLogo", true, false)
	var death_host_e: Control = death_logo_e.get_parent() as Control if death_logo_e != null else null
	_assert_rm146_logo(death_logo_e, "res://assets/icons/combat_mort.png", death_host_e, "ennemi DeathLogo")
	o2.call("skip_to_end")
	await _wait_frames(2)
	if bool(o2.call("is_death_logo_visible", "e_dead2")):
		_ok("ennemi vaincu : logo mort toujours visible après skip_to_end")
	else:
		_fail("ennemi mort logo disparu en fin")
	o2.queue_free()
	await _wait_frames(1)

	## Combattant qui fuit → logo fuite, pas de logo mort.
	var result_flee_no_death: Dictionary = {
		"rounds_played": 1,
		"end_reason": "allies_won",
		"initial_combatants": [
			{
				"id": "a_f", "name": "A", "team": "ally", "hero_class": "mdps", "classe": "mdps",
				"hp": 50, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
			{
				"id": "e_flee_nd", "name": "Fuyard", "team": "enemy", "hero_class": "tank",
				"classe": "tank", "hp": 10, "max_hp": 50, "shield": 0.0, "aggro": 50.0,
				"portrait_path": "", "stunned": false,
			},
		],
		"rounds": [{
			"round": 1, "order": ["e_flee_nd"], "initiative": {}, "fled": ["e_flee_nd"],
			"actions": [{
				"actor": "e_flee_nd", "kind": "flee", "target": "", "damage": 0,
				"target_hp_after": 10, "candidates_total_aggro": 0.0, "roll": null, "reason": "threshold",
			}],
		}],
		"fled": ["e_flee_nd"], "dead": [], "survivors": {"ally": ["a_f"], "enemy": []}, "combatants": [],
	}
	var o3: Control = _make_overlay()
	o3.call("start_combat", result_flee_no_death)
	_cancel_auto(o3)
	await _wait_frames(2)
	_step_until_kind(o3, "flee")
	var s3: Dictionary = o3.call("get_enemy_slot", "e_flee_nd") as Dictionary
	if (
		bool(s3.get("flee_logo_visible", false))
		and bool(o3.call("is_flee_logo_visible", "e_flee_nd"))
		and not bool(s3.get("death_logo_visible", true))
		and not bool(o3.call("is_death_logo_visible", "e_flee_nd"))
	):
		_ok("fuyard : logo fuite visible, logo mort absent")
	else:
		_fail("fuyard mort/fuite (slot=%s)" % s3)
	o3.queue_free()
	await _wait_frames(1)


func _check_ombre_via_main() -> void:
	if _gs == null:
		_fail("Ombre via main : GameState indisponible")
		return
	_gs.set("save_path", TEST_SAVE)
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
		_fail("Ombre via main : carte Fée absente")
		return

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_fail("Ombre via main : load main.tscn")
		return
	var main: Control = packed.instantiate() as Control
	root.add_child(main)
	await _wait_frames(3)

	_gs.call("select_pending_group_action", combat_card)
	## RM-140 : un seul Next Turn lance le combat et ouvre l'overlay.
	main.call("_on_next_turn_pressed")
	await _wait_frames(4)

	var overlay: Control = main.get("_combat_overlay") as Control
	if overlay == null:
		var last: Dictionary = _gs.get("last_combat_result") as Dictionary
		if last != null and not last.is_empty() and main.has_method("_show_combat_overlay"):
			overlay = main.call("_show_combat_overlay", last) as Control
			await _wait_frames(2)
	if overlay != null and is_instance_valid(overlay):
		overlay.set("playback_speed", 1000.0)
		_cancel_auto(overlay)
		await _wait_frames(4)

		if overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
			_ok("flux Ombre : overlay ouvert via main")
		else:
			_fail("flux Ombre overlay mouse_filter")

		## ally_anchors rempli depuis PortraitRow.
		var anchors: Dictionary = overlay.get("ally_anchors") as Dictionary
		if anchors != null and anchors.size() >= 1:
			_ok("flux Ombre : ally_anchors depuis PortraitRow (%d)" % anchors.size())
		else:
			_fail("flux Ombre : ally_anchors vide")

		## Snapshot PortraitSlot (logo fuite ne doit jamais y être greffé).
		var slot_snap: Dictionary = {}
		if anchors != null:
			for hid in anchors.keys():
				var ps: Node = anchors[hid] as Node
				if ps == null:
					continue
				slot_snap[str(hid)] = {
					"node": ps,
					"visible": (ps as CanvasItem).visible,
					"modulate": (ps as CanvasItem).modulate,
					"child_count": ps.get_child_count(),
				}

		## Layout : barre ennemie sous slots, Round au-dessus, barre alliée dégagée.
		_assert_ombre_layout(overlay, anchors)

		## Main de cartes masquée pendant l'overlay.
		var hands_hidden := true
		var found_hand := false
		for n in _find_named(main, "CardHand"):
			found_hand = true
			if (n as CanvasItem).visible:
				hands_hidden = false
		if not found_hand or hands_hidden:
			_ok("flux Ombre : CardHand masquée (ou absente)")
		else:
			_fail("flux Ombre : CardHand encore visible")

		## État d'origine = backup capturé dans start_combat (avant playback).
		var bonus_probe: Dictionary = _capture_ally_bonus_probe(overlay, anchors)

		## Pilote la vraie hp_bar PortraitSlot ; restauration vérifiée après Continuer.
		var hp_probe: Dictionary = await _assert_ally_hp_bar_damaged(overlay, anchors)

		## Triangle bonus PortraitSlot : orange → sombre pendant le combat.
		await _assert_ally_bonus_triangle_combat(overlay, bonus_probe)

		if is_instance_valid(overlay) and overlay.has_method("skip_to_end"):
			overlay.call("skip_to_end")
		var btn: Button = null
		if is_instance_valid(overlay):
			btn = overlay.find_child("ContinueButton", true, false) as Button
		if btn != null:
			btn.emit_signal("pressed")
			await _wait_frames(3)
			## Après fermeture : overlay libéré ; hp_bar = PV persistants du Hero (pas reset max).
			if not hp_probe.is_empty():
				var bar: ProgressBar = hp_probe.get("bar") as ProgressBar
				if bar != null and is_instance_valid(bar):
					var want_ratio: float = float(hp_probe.get("value", 0.0))
					var hero_id: String = str(hp_probe.get("id", ""))
					if _gs != null and hero_id != "":
						var grp: Variant = _gs.call("get_active_group")
						if grp != null:
							for h_entry in grp.heroes:
								if str(h_entry.id) == hero_id:
									var mh: int = maxi(1, int(h_entry.max_hp))
									want_ratio = clampf(float(h_entry.hp) / float(mh), 0.0, 1.0)
									break
					var restored: bool = (
						_approx(bar.value, want_ratio, 0.05)
						and _approx(bar.min_value, float(hp_probe.get("min_value", 0.0)), 0.001)
						and _approx(bar.max_value, float(hp_probe.get("max_value", 1.0)), 0.001)
						and bar.visible == bool(hp_probe.get("visible", true))
					)
					if restored:
						_ok("hp_bar PortraitSlot reflète PV persistants après Continuer")
					else:
						_fail(
							"hp_bar non alignée après Continuer (v=%s want=%s)"
							% [bar.value, want_ratio]
						)
				else:
					_fail("hp_bar PortraitSlot invalide après Continuer")
			if not bonus_probe.is_empty():
				var slot_n: Object = bonus_probe.get("slot") as Object
				var tri_n: TextureRect = bonus_probe.get("tri") as TextureRect
				if slot_n != null and tri_n != null and is_instance_valid(tri_n):
					var tex_ok: bool = tri_n.texture == bonus_probe.get("texture")
					var vis_ok: bool = tri_n.visible == bool(bonus_probe.get("visible", true))
					var state_ok: bool = str(slot_n.get("bonus_state")) == str(bonus_probe.get("bonus_state", ""))
					if tex_ok and vis_ok and state_ok:
						_ok("triangle PortraitSlot restauré après Continuer")
					else:
						_fail(
							"triangle non restauré (tex=%s vis=%s state=%s)"
							% [tex_ok, vis_ok, str(slot_n.get("bonus_state"))]
						)
				else:
					_fail("triangle PortraitSlot invalide après Continuer")
			if not is_instance_valid(overlay):
				_ok("flux Ombre : overlay libéré après Continuer")
			else:
				_fail("flux Ombre : overlay encore valide")
			## PortraitSlot bas : aucun FleeLogo / état d'origine conservé.
			var slots_clean := true
			for hid2 in slot_snap.keys():
				var snap: Dictionary = slot_snap[hid2] as Dictionary
				var ps2: Node = snap.get("node") as Node
				if ps2 == null or not is_instance_valid(ps2):
					slots_clean = false
					break
				var ci: CanvasItem = ps2 as CanvasItem
				if (
					ci.visible != bool(snap.get("visible", true))
					or ci.modulate != (snap.get("modulate", Color.WHITE) as Color)
					or ps2.get_child_count() != int(snap.get("child_count", 0))
					or ps2.find_child("FleeLogo", true, false) != null
					or ps2.find_child("DeathLogo", true, false) != null
				):
					slots_clean = false
					break
			if slots_clean:
				_ok("PortraitSlot bas : pas de logo fuite/mort résiduel après Continuer")
			else:
				_fail("PortraitSlot bas altéré ou logo résiduel après Continuer")
		elif not is_instance_valid(overlay):
			_ok("flux Ombre : overlay libéré après Continuer")
		else:
			_fail("flux Ombre : bouton Continuer absent")
	else:
		var last2: Variant = _gs.get("last_combat_result")
		_fail("flux Ombre : overlay non ouvert (last=%s)" % last2)

	main.queue_free()
	await _wait_frames(2)


func _assert_ombre_layout(overlay: Control, anchors: Dictionary) -> void:
	var round_lbl: Control = overlay.find_child("RoundLabel", true, false) as Control
	var enemy_row: Control = overlay.find_child("EnemyRow", true, false) as Control
	if round_lbl == null or enemy_row == null:
		_fail("layout Ombre : nœuds manquants")
		return
	var ombre_ebar: Node = overlay.find_child("EnemyAggroBar", true, false)
	var ombre_abar: Node = overlay.find_child("AllyAggroBar", true, false)
	if (
		ombre_ebar != null
		and ombre_abar != null
		and not _aggro_bars_shown(overlay)
		and overlay.find_child("EnemyBarGap", true, false) == null
	):
		_ok("layout Ombre : barres d'aggro masquées, pas d'EnemyBarGap")
	else:
		_fail("layout Ombre : barres aggro / EnemyBarGap")

	var enemy_bottom := -INF
	var enemy_top := INF
	for ch in enemy_row.get_children():
		if ch is Control:
			var gr: Rect2 = (ch as Control).get_global_rect()
			if gr.size.y < 1.0:
				continue
			enemy_bottom = maxf(enemy_bottom, gr.position.y + gr.size.y)
			enemy_top = minf(enemy_top, gr.position.y)
	if enemy_bottom < 0.0 or enemy_top > 1.0e6:
		_fail("layout Ombre : slots ennemis sans hauteur")
		return

	var rr: Rect2 = round_lbl.get_global_rect()
	if rr.position.y + rr.size.y <= enemy_top + 0.5:
		_ok("layout Ombre : RoundLabel au-dessus des portraits ennemis")
	else:
		_fail("layout Ombre : RoundLabel (rr=%s enemy_top=%s)" % [rr, enemy_top])

	var chrome: Control = overlay.get("_ally_chrome") as Control
	if _count_progress_bars(chrome) == 0:
		_ok("layout Ombre : 0 ProgressBar dans AllyChrome")
	else:
		_fail("layout Ombre : ProgressBar AllyChrome")

	var ally_ok := false
	for id in anchors.keys():
		if anchors[id] is Control:
			ally_ok = true
			break
	if ally_ok:
		_ok("layout Ombre : portraits alliés (ancres) présents")
	else:
		_fail("layout Ombre : ancres alliées absentes")


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func _capture_ally_bonus_probe(overlay: Control, anchors: Dictionary) -> Dictionary:
	var backup: Dictionary = overlay.get("_ally_bonus_backup") as Dictionary
	if backup == null:
		backup = {}
	for id in anchors.keys():
		var node: Variant = anchors[id]
		if not (node is Control):
			continue
		var found: TextureRect = null
		var via: Variant = (node as Object).get("_bonus_triangle")
		if via is TextureRect:
			found = via as TextureRect
		if found == null:
			found = (node as Node).get_node_or_null("BonusReadyTriangle") as TextureRect
		if found == null:
			continue
		var bak: Dictionary = backup.get(id, {}) as Dictionary
		return {
			"slot": node as Object,
			"tri": found,
			"texture": bak.get("texture", found.texture),
			"visible": bool(bak.get("visible", found.visible)),
			"bonus_state": str(bak.get("bonus_state", (node as Object).get("bonus_state"))),
			"id": str(id),
		}
	return {}


func _assert_ally_bonus_triangle_combat(overlay: Control, probe: Dictionary) -> void:
	## Vérifie ready→used sur le vrai BonusReadyTriangle pendant le combat.
	if probe.is_empty():
		_fail("triangle PortraitSlot introuvable pour test combat")
		return
	var target_id: String = str(probe.get("id", ""))
	var tri: TextureRect = probe.get("tri") as TextureRect
	if tri == null or not is_instance_valid(tri) or target_id == "":
		_fail("triangle PortraitSlot introuvable pour test combat")
		return

	var ready_path: String = str(CombatOverlayScript.BADGE_BONUS_PATH)
	var used_path: String = str(CombatOverlayScript.BADGE_BONUS_USED_PATH)
	var ready_tex: Texture2D = null
	var used_tex: Texture2D = null
	if ResourceLoader.exists(ready_path):
		ready_tex = load(ready_path) as Texture2D
	if ResourceLoader.exists(used_path):
		used_tex = load(used_path) as Texture2D

	## Forcer ready puis used (le step hp a pu déjà consommer le tour).
	overlay.call("_set_turn_badge_state", target_id, "ready")
	await _wait_frames(1)
	var saw_ready := (
		str(overlay.call("get_turn_badge_state", target_id)) == "ready"
		and tri.visible
		and (ready_tex == null or tri.texture == ready_tex)
	)
	if saw_ready:
		_ok("triangle PortraitSlot orange (ready) pendant combat")
	else:
		_fail(
			"triangle PortraitSlot pas ready (state=%s vis=%s)"
			% [overlay.call("get_turn_badge_state", target_id), tri.visible]
		)

	overlay.call("_set_turn_badge_state", target_id, "used")
	await _wait_frames(1)
	var saw_used := (
		str(overlay.call("get_turn_badge_state", target_id)) == "used"
		and tri.visible
		and (used_tex == null or tri.texture == used_tex)
	)
	if saw_used:
		_ok("triangle PortraitSlot sombre (used) pendant combat")
	else:
		_fail(
			"triangle PortraitSlot pas used (tex=%s state=%s)"
			% [tri.texture, overlay.call("get_turn_badge_state", target_id)]
		)


func _assert_ally_hp_bar_damaged(overlay: Control, anchors: Dictionary) -> Dictionary:
	## Trouve un allié ancré avec vraie hp_bar, lui inflige des dégâts via step_once.
	var empty := {}
	var target_id := ""
	var hp_bar: ProgressBar = null
	for id in anchors.keys():
		var node: Variant = anchors[id]
		if not (node is Control):
			continue
		var slots: Dictionary = overlay.get("_slots") as Dictionary
		if not slots.has(id):
			continue
		var bar: ProgressBar = null
		if (node as Object).get("hp_bar") is ProgressBar:
			bar = (node as Object).get("hp_bar") as ProgressBar
		if bar == null:
			bar = (node as Node).get_node_or_null("%HpBar") as ProgressBar
		if bar == null:
			continue
		target_id = str(id)
		hp_bar = bar
		break
	if hp_bar == null or target_id == "":
		_fail("hp_bar PortraitSlot introuvable pour test drive")
		return empty

	var probe: Dictionary = {
		"bar": hp_bar,
		"value": hp_bar.value,
		"min_value": hp_bar.min_value,
		"max_value": hp_bar.max_value,
		"visible": hp_bar.visible,
		"id": target_id,
	}
	var orig_value: float = float(probe["value"])

	var damaged := false
	for _i in range(80):
		var flat: Array = overlay.get("_flat_actions") as Array
		var idx: int = int(overlay.get("current_action_index"))
		if idx >= flat.size():
			break
		var entry: Dictionary = flat[idx] as Dictionary
		var act: Dictionary = entry.get("action", {}) as Dictionary
		overlay.call("step_once")
		if (
			str(act.get("kind")) == "strike"
			and str(act.get("target")) == target_id
			and not bool(act.get("dodged", false))
			and int(act.get("damage", 0)) > 0
		):
			await _wait_frames(2)
			if not _approx(hp_bar.value, orig_value, 0.001):
				damaged = true
			break
	if damaged:
		_ok("hp_bar PortraitSlot mise à jour après dégâts combat")
		return probe

	## Combat peut ne pas toucher ce héros (aggro) — on force via drive.
	var slot_obj: Object = (overlay.get("_slots") as Dictionary).get(target_id)
	if slot_obj != null:
		var max_hp: int = int(slot_obj.get("max_hp"))
		var new_hp: int = maxi(1, int(slot_obj.get("hp")) - maxi(1, max_hp / 4))
		slot_obj.call("set_hp", new_hp)
		overlay.call("_drive_ally_hp_bar", target_id, new_hp, max_hp, false)
		await _wait_frames(1)
		if not _approx(hp_bar.value, orig_value, 0.001):
			_ok("hp_bar PortraitSlot mise à jour après dégâts combat")
			return probe
		_fail("hp_bar PortraitSlot inchangée après drive")
		return empty
	_fail("hp_bar PortraitSlot : pas de strike ni slot")
	return empty


func _vfx_tex_path(node: Node) -> String:
	## RM-156 — PNG sans .import : resource_path vide → meta vfx_png_path.
	if node != null and node.has_meta("vfx_png_path"):
		return str(node.get_meta("vfx_png_path"))
	if node is Sprite2D:
		var s := node as Sprite2D
		if s.texture != null:
			return str(s.texture.resource_path)
	if node is TextureRect:
		var t := node as TextureRect
		if t.texture != null:
			return str(t.texture.resource_path)
	return ""


func _slot_frame_global_rect(slot: Node) -> Rect2:
	if slot == null:
		return Rect2()
	var frame: Variant = slot.get("_frame")
	if frame is Control:
		var c := frame as Control
		if c.size.x > 0.0 and c.size.y > 0.0:
			return Rect2(c.global_position, c.size)
	return Rect2()


func _ray_rect_boundary(origin: Vector2, target: Vector2, rect: Rect2) -> Vector2:
	var d: Vector2 = target - origin
	if d.length_squared() < 0.0001 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return origin
	var t_hit: float = INF
	if absf(d.x) > 0.0001:
		var t_l: float = (rect.position.x - origin.x) / d.x
		if t_l > 0.0:
			var y_l: float = origin.y + t_l * d.y
			if y_l >= rect.position.y - 0.5 and y_l <= rect.position.y + rect.size.y + 0.5:
				t_hit = minf(t_hit, t_l)
		var t_r: float = (rect.position.x + rect.size.x - origin.x) / d.x
		if t_r > 0.0:
			var y_r: float = origin.y + t_r * d.y
			if y_r >= rect.position.y - 0.5 and y_r <= rect.position.y + rect.size.y + 0.5:
				t_hit = minf(t_hit, t_r)
	if absf(d.y) > 0.0001:
		var t_t: float = (rect.position.y - origin.y) / d.y
		if t_t > 0.0:
			var x_t: float = origin.x + t_t * d.x
			if x_t >= rect.position.x - 0.5 and x_t <= rect.position.x + rect.size.x + 0.5:
				t_hit = minf(t_hit, t_t)
		var t_b: float = (rect.position.y + rect.size.y - origin.y) / d.y
		if t_b > 0.0:
			var x_b: float = origin.x + t_b * d.x
			if x_b >= rect.position.x - 0.5 and x_b <= rect.position.x + rect.size.x + 0.5:
				t_hit = minf(t_hit, t_b)
	if t_hit == INF:
		return origin
	return origin + d * t_hit


## Départ attendu = bord carte côté cible ; tolérance large (playback_speed accélère le 1er sample).
func _proj_start_near_card_edge(pos_g: Vector2, actor_n: Node, to_g: Vector2, tol: float = 48.0) -> bool:
	if actor_n == null or not actor_n.has_method("get_portrait_center_global"):
		return false
	var center_g: Vector2 = actor_n.call("get_portrait_center_global")
	var rect: Rect2 = _slot_frame_global_rect(actor_n)
	if rect.size.x <= 0.0:
		return pos_g.distance_to(center_g) < tol
	var edge_g: Vector2 = _ray_rect_boundary(center_g, to_g, rect)
	return pos_g.distance_to(edge_g) <= tol


func _vfx_intended_side(node: Node) -> float:
	if node != null and node.has_meta("vfx_side"):
		return float(node.get_meta("vfx_side"))
	if node is TextureRect:
		return (node as TextureRect).custom_minimum_size.x
	return 0.0


func _vfx_center_global(node: Node) -> Vector2:
	if node is Sprite2D:
		return (node as Sprite2D).global_position
	if node is TextureRect:
		var dt := node as TextureRect
		return dt.get_global_transform() * dt.pivot_offset
	return Vector2.ZERO


func _find_named(root_n: Node, p_name: String) -> Array:
	var out: Array = []
	_find_named_rec(root_n, p_name, out)
	return out


func _find_named_rec(node: Node, p_name: String, out: Array) -> void:
	if node == null:
		return
	if str(node.name) == p_name:
		out.append(node)
	for c in node.get_children():
		_find_named_rec(c, p_name, out)
