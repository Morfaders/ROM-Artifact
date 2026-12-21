class_name CombatOverlay
extends Control

## Overlay plein écran de combat animé (RM-138 / RM-140).
## Construit en code. Bloque la souris pendant la lecture.
## Portraits alliés = PortraitSlot existants (ally_anchors) ; pas de doublon.
##
## Séquence strike (durées / playback_speed) :
##   1 highlight acteur → 2 barre d'aggro brève (camp adverse) → point de tirage
##   → 3 projectile acteur → cible (trajet direct)
##   → 4 impact (dégâts / esquive / bouclier / vaincu)
## Aggro : calcul moteur inchangé ; barre visible brièvement avant chaque frappe.

signal playback_finished(result: Dictionary)
signal closed

const TOP_MARGIN := 48.0
const ROUND_LABEL_GAP := 8.0
const AGGRO_BAR_WIDTH_RATIO := 0.60
const AGGRO_BAR_HEIGHT := 7.5
## Décalage pour centrer la barre fine sur l'emplacement de l'ancienne barre 15 px.
const AGGRO_BAR_CENTER_NUDGE := 3.75
const AGGRO_BAR_MIN_WIDTH := 360.0
const AGGRO_ROLL_NODE_SIZE := 30.0
## Marge sous le bas des cartes ennemies (noms / PV / statut inclus).
const ENEMY_BAR_GAP := 20.0
## Marge entre le haut des portraits alliés et le bas de la barre (triangles bonus ~27 px).
const ALLY_BAR_GAP := 36.0
## Alias conservé (tests / anciens appels) — même valeur que ALLY_BAR_GAP.
const ALLY_BAR_MARGIN := ALLY_BAR_GAP
const Z_OVERLAY := 80
const VEIL_ALPHA := 0.40
const SHIELD_ICON := "res://assets/icons/stats/bouclier.png"
## Médaillons ronds (bord doré dans la texture) — fuite / mort sur portraits.
const FLEE_ICON := "res://assets/icons/combat_fuite.png"
const DEATH_ICON := "res://assets/icons/combat_mort.png"
const FLEE_LOGO_RATIO := 0.50
const FLEE_LOGO_MIN := 52.0
const FLEE_LOGO_MAX := 56.0
## Même gabarit que le logo de fuite (médaillon centré sur le portrait).
const DEATH_LOGO_RATIO := FLEE_LOGO_RATIO
const DEATH_LOGO_MIN := FLEE_LOGO_MIN
const DEATH_LOGO_MAX := FLEE_LOGO_MAX
const SPARK_PATH := "res://assets/ui/gold_spark.png"
## RM-144 — effets d'attaque par classe (PNG 256×256) + bouclier de blocage.
const CLASS_ATTACK_VFX_PATHS := {
	"tank": "res://assets/vfx/combat/vfx_tank.png",
	"mdps": "res://assets/vfx/combat/vfx_fighter.png",
	"fighter": "res://assets/vfx/combat/vfx_fighter.png",
	"assassin": "res://assets/vfx/combat/vfx_assassin.png",
	"rdps": "res://assets/vfx/combat/vfx_rdps.png",
	"magicien": "res://assets/vfx/combat/vfx_mage.png",
	"mage": "res://assets/vfx/combat/vfx_mage.png",
	"support": "res://assets/vfx/combat/vfx_support.png",
}
const BLOCK_SHIELD_VFX_PATH := "res://assets/vfx/combat/vfx_block_shield.png"
const DODGE_VFX_PATH := "res://assets/vfx/combat/vfx_dodge.png"
const IMPACT_DAGGER_VFX_PATH := "res://assets/vfx/combat/vfx_impact_dagger.png"
const VFX_FRAMES_ROOT := "res://assets/vfx/combat/frames/"
const VFX_FRAME_NATIVE := 256.0
const VFX_FRAME_STEP := 0.10
const ATTACK_VFX_SIZE := 76.0
const ATTACK_VFX_SIZE_LARGE := 100.0
const BLOCK_SHIELD_VFX_SIZE := 88.0
const DODGE_VFX_SIZE := 88.0
const IMPACT_DAGGER_VFX_MIN := 80.0
const IMPACT_DAGGER_VFX_MAX := 120.0
const HIT_FLASH_COLOR := Color(1.9, 1.95, 2.1, 1.0)
const HIT_KNOCKBACK_PX := 5.0
## Axe naturel des VFX directionnels (pointe / tête vers le haut-droite).
const ATTACK_VFX_NATURAL_ANGLE := -PI / 4.0
## Impact du tank en bas de l'image (vers le bas).
const TANK_VFX_IMPACT_ANGLE := PI / 2.0
## RDPS : tête brillante en bas-gauche de vfx_rdps.png (pas haut-droite).
const RDPS_VFX_NATURAL_ANGLE := 3.0 * PI / 4.0
## Croissant de lune de feu (fighter) : dos bombé vers la cible, cornes vers l'arrière.
## = deg_to_rad(-116.1) — remplace l'ancienne rotation PI/4 pour le fighter uniquement.
const FIGHTER_VFX_CRESCENT_OFFSET := -2.0264
## RM-156 — textures projectile (overrides séparés des impacts / CLASS_ATTACK_VFX_PATHS).
const PROJECTILE_TEX_PATHS := {
	"tank": "res://assets/vfx/combat/new_vfx_tank.png",
	"assassin": "res://assets/vfx/combat/vfx_assassin_v2.png",
	"rdps": "res://assets/vfx/combat/vfx_rdps_v2.png",
	"mdps": "res://assets/vfx/combat/vfx_fighter_v2.png",
	"fighter": "res://assets/vfx/combat/vfx_fighter_v2.png",
}
## RM-156 — couches de traînée (absentes pour assassin / rdps).
const PROJECTILE_TRAIL_PATHS := {
	"tank": "res://assets/vfx/combat/trail_tank.png",
	"mdps": "res://assets/vfx/combat/trail_fighter_v7.png",
	"fighter": "res://assets/vfx/combat/trail_fighter_v7.png",
	"magicien": "res://assets/vfx/combat/trail_mage.png",
	"mage": "res://assets/vfx/combat/trail_mage.png",
	"support": "res://assets/vfx/combat/beam_support.png",
}
const HIBOU_CARD := "res://assets/cards/combat_fee_hibou.png"
const CAILLOU_CARD := "res://assets/cards/combat_caillou.png"
const FEE_CARD := "res://assets/cards/combat_fee.png"
const SQUELETTE_PORTRAIT := "res://assets/portraits/squelette.png"
## Cartes combat 2:3 — AtlasTexture haut/centre (pas PortraitCrop héros).
const TALL_COMBAT_CARDS: PackedStringArray = [HIBOU_CARD, CAILLOU_CARD, FEE_CARD, SQUELETTE_PORTRAIT]
## Cadrages exacts (images 768×1152) — nom de fichier → région AtlasTexture.
## Hibou / Caillou / Fée : cadrages Anthony. Squelette : crâne en haut d'image, carré 768 collé en haut.
const COMBAT_PORTRAIT_CROPS: Dictionary = {
	"combat_caillou.png": Rect2(0, 138, 768, 768),
	"combat_fee_hibou.png": Rect2(0, 189, 768, 768),
	"combat_fee.png": Rect2(0, 39, 768, 768),
	"squelette.png": Rect2(0, 0, 768, 768),
}
## Contour médaillon mort (rouge sombre, distinct du doré « fuite »).
## Triangle action bonus = « a déjà joué ce round » (mêmes assets que PortraitSlot).
const BADGE_BONUS_PATH := "res://assets/cards/badge_bonus_orange.png"
const BADGE_BONUS_USED_PATH := "res://assets/cards/badge_bonus_orange_used.png"
const BONUS_BADGE_SIZE := 24.0
const BONUS_TRI_GAP := 3.0

## Durées de base (s) — divisées par playback_speed.
const T_HIGHLIGHT := 0.55
const T_AGGRO_UPDATE := 0.45
const T_AGGRO_READ := 0.30
const T_AGGRO_BAR_IN := 0.20
const T_AGGRO_NODE_IN := 0.15
const T_AGGRO_BAR_HOLD := 0.20
const T_AGGRO_BAR_OUT := 0.10
const T_CURSOR_SWEEP := 0.85
const T_CURSOR_PAUSE := 0.35
const T_PROJECTILE_1 := 0.25
const T_PROJECTILE_2 := 0.20
const T_IMPACT := 0.75
const T_BETWEEN_ROUNDS := 0.60
const T_STUNNED := 0.90
const T_FLEE_TELEGRAPH := 0.50
const T_FLEE_RESOLVE := 0.40
const T_NO_TARGET := 0.90
const T_STRIKE_TAIL := 0.12
const T_FLOAT_TEXT := 0.70
const T_HP_TWEEN := 0.28

const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1)
const COLOR_TEXT := Color(0.925, 0.91, 0.875, 1)
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1)
const COLOR_DEFEAT := Color(0.45, 0.45, 0.48, 1)
## Écran de fin de combat v5g (preview 1600×900, jeu 1280×720 → ×0,8).
const END_PREVIEW_SIZE := Vector2(1600.0, 900.0)
const END_PORTRAIT_W := 220.0
const END_PORTRAIT_H := 330.0
const END_SLOT_GAP := 12.0
const END_ROW_OFFSET := 36.0
const END_HP_BAR_H := 10.0
const END_STAMINA_BAR_H := 7.0
const END_FRAME_BORDER := 3.0
const END_INTRO_SEC := 0.48
const END_INTRO_SLIDE := 90.0
## Présentation « Combat » avant le round 1 (réutilise l'écran de fin v5g).
const T_INTRO_HOLD := 1.6
const T_INTRO_FADE_OUT := 0.35
const CONTINUE_BTN_W := 240.0
const CONTINUE_BTN_H := 56.0
const CONTINUE_BTN_FONT := 23.0
## Bouton ponctuel « Passer » pendant la lecture (pas l'option persistante).
## Tient dans CardDropZone (120×180) avec marge intérieure.
const SKIP_BTN_W := 104.0
const SKIP_BTN_H := 40.0
const SKIP_BTN_FONT := 16.0
const SKIP_BTN_Z := 10
const SKIP_SLOT_INSET := 8.0
const SKIP_SLOT_FALLBACK := Vector2(120.0, 180.0)
const INTRO_TITLE := "Combat"
const END_AFFILIATE_FRAME := Color(0.65, 0.38, 0.85, 1.0)
const END_ENEMY_FRAME := Color(0.816, 0.314, 0.235, 1.0) ## #d0503c
const END_ENEMY_FRAME_MINOR := Color(0.478, 0.490, 0.522, 1.0) ## #7a7d85
## Palette exacte de CharacterDetailPanel.CROYANCE_THRESHOLDS (évite le préchargement GameState).
const END_CROYANCE_HAUT := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const END_CROYANCE_AMICAL := Color(0.361, 0.729, 0.494, 1) ## #5cba7e
const END_CROYANCE_NEUTRE := Color(0.29, 0.557, 0.769, 1) ## #4a8ec4
const END_CROYANCE_BAS := Color(0.878, 0.478, 0.165, 1) ## #e07a2a
const END_CROYANCE_TRES_BAS := Color(0.816, 0.314, 0.235, 1) ## #d0503c
const END_CROYANCE_MENACE := Color(0.047, 0.055, 0.071, 1) ## #0c0e12
const END_MAX_ROUNDS_LABEL := 6
const END_REWARD_ICON_OR := "res://assets/icons/currencies/or.png"
const END_REWARD_ICON_GEMMES := "res://assets/icons/currencies/gemmes.png"
const END_REWARD_ICON_ARTEFACTS := "res://assets/icons/currencies/artefacts.png"
const END_REWARD_ICON_SKELETON_RING := "res://assets/cards/item_skeleton_ring.png"
const END_REWARD_ICON_ITEMS := "res://assets/cards/icon_tresor_white.png"
const END_REWARD_TINT_OR := Color("e8b931")
const END_REWARD_TINT_GEMMES := Color("36b5ff")
const END_REWARD_TINT_ARTEFACTS := Color("e83b1e")
const END_REWARD_TINT_ITEMS := Color("d9c27a")
const END_REWARD_ORDER: PackedStringArray = ["or", "gemmes", "artefacts", "items"]

## Pas de texte dessiné dans _AggroBar (RM-140) — exposé pour les tests.
const AGGRO_BAR_DRAWS_TEXT := false

const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const PortraitStatBars := preload("res://scripts/ui/portrait_stat_bars.gd")
const HeroSheetContentLib := preload("res://scripts/ui/hero_sheet_content.gd")
const CombatEndEnergyBarScript := preload("res://scripts/ui/combat_end_energy_bar.gd")
const SystemFrameScript := preload("res://scripts/ui/system_frame.gd")
const _AggroBar = preload("res://scripts/ui/combat/aggro_bar.gd")
const _CombatantSlot = preload("res://scripts/ui/combat/combatant_slot.gd")
const _CombatVfxController = preload("res://scripts/ui/combat/combat_vfx_controller.gd")

## Multiplie toutes les durées d'animation (ex. 1000 pour tests rapides).
var playback_speed: float = 1.0

## id héros/combattant allié → Control (PortraitSlot existant). À remplir avant start_combat.
var ally_anchors: Dictionary = {}

var current_round: int = 0
var current_action_index: int = 0

var _result: Dictionary = {}
var _playing: bool = false
var _finished: bool = false
var _cancel_auto: bool = false
var _slots: Dictionary = {} ## id -> slot Control
var _base_aggro: Dictionary = {} ## id -> float
var _id_to_classe: Dictionary = {} ## id -> class_key
var _flat_actions: Array = [] ## {round:int, action:Dictionary}
var _enemy_segments: Array = []
var _ally_segments: Array = []
var _enemy_bar: _AggroBar
var _ally_bar: _AggroBar
var _enemy_row: HBoxContainer
var _combat_root: VBoxContainer
var _round_label: Label
var _fx_layer: Control
var _ally_chrome: Control
var _banner: Control
var _banner_label: Label
var _banner_ally_row: HBoxContainer
var _banner_enemy_row: HBoxContainer
var _banner_ally_host: Control
var _banner_enemy_host: Control
var _banner_global_rewards: HBoxContainer
var _banner_combat_rewards: VBoxContainer
var _banner_bottom_veil: ColorRect
var _continue_btn: Button
var _continue_host: Control
var _continue_frame: Control
var _skip_btn: Button
## Rect global optionnel du slot carte bas-droite (fourni par main.gd).
var _skip_anchor_rect: Rect2 = Rect2()
var _skip_drop_zone: Control = null
var _intro_title: Label
## "" | "intro" | "end" — même bannière, rendu factorisé.
var _presentation_mode: String = ""
var _intro_active: bool = false
var _intro_cancelled: bool = false
var _intro_gen: int = 0
var _end_intro_played: bool = false
## id → stamina de début de combat (si connue).
var _end_initial_stamina: Dictionary = {}
var _veil: ColorRect
var _enemy_cursor_ratio: float = 0.0
var _ally_cursor_ratio: float = 0.0
var _active_tweens: Array = []
var _portrait_size: Vector2 = Vector2(96, 96)
## id allié → {value, min_value, max_value, visible} de la vraie hp_bar PortraitSlot.
var _ally_hp_backup: Dictionary = {}
var _ally_hp_restored: bool = false
var _hp_tweens: Dictionary = {} ## id -> Tween
## id → "ready" | "used" | "hidden" (tour courant).
var _turn_badge_states: Dictionary = {}
## id allié → {texture, visible, modulate, bonus_state} du vrai BonusReadyTriangle.
var _ally_bonus_backup: Dictionary = {}
var _ally_bonus_restored: bool = false
var _badge_ready_tex: Texture2D = null
var _badge_used_tex: Texture2D = null
var _vfx: _CombatVfxController


func _ready() -> void:
	_ensure_built()


func set_ally_anchors(anchors: Dictionary) -> void:
	ally_anchors = anchors.duplicate()
	_portrait_size = _resolve_portrait_size()
	_relayout_chrome()


func is_playing() -> bool:
	return _playing and not _finished


func get_base_timings() -> Dictionary:
	return {
		"highlight": T_HIGHLIGHT,
		"aggro_update": T_AGGRO_UPDATE,
		"aggro_read": T_AGGRO_READ,
		"cursor": T_CURSOR_SWEEP,
		"cursor_pause": T_CURSOR_PAUSE,
		"projectile": T_PROJECTILE_1 + T_PROJECTILE_2,
		"projectile_1": T_PROJECTILE_1,
		"projectile_2": T_PROJECTILE_2,
		"impact": T_IMPACT,
		"between_rounds": T_BETWEEN_ROUNDS,
		"stunned": T_STUNNED,
		"flee": T_FLEE_TELEGRAPH + T_FLEE_RESOLVE,
		"no_target": T_NO_TARGET,
	}


static func _is_tall_combat_card(path: String) -> bool:
	if path in TALL_COMBAT_CARDS:
		return true
	var base: String = path.get_file()
	if COMBAT_PORTRAIT_CROPS.has(base):
		return true
	return (
		base == "combat_fee_hibou.png"
		or base == "combat_caillou.png"
		or base == "combat_fee.png"
		or base == "squelette.png"
	)


## Région AtlasTexture pour un portrait de combat (cadrage Anthony si connu).
static func combat_portrait_crop_region(path: String, tex_size: Vector2 = Vector2.ZERO) -> Rect2:
	var base: String = path.get_file() if path.contains("/") or path.contains("\\") else path
	if not COMBAT_PORTRAIT_CROPS.has(base):
		return Rect2()
	var crop: Rect2 = COMBAT_PORTRAIT_CROPS[base] as Rect2
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return crop
	var x: float = clampf(crop.position.x, 0.0, maxf(0.0, tex_size.x - 1.0))
	var y: float = clampf(crop.position.y, 0.0, maxf(0.0, tex_size.y - 1.0))
	var w: float = minf(crop.size.x, tex_size.x - x)
	var h: float = minf(crop.size.y, tex_size.y - y)
	return Rect2(x, y, w, h)


func get_enemy_slot(id: String) -> Dictionary:
	return _slot_state(id, "enemy")


func get_ally_slot(id: String) -> Dictionary:
	return _slot_state(id, "ally")


## Logo « fuite » visible sur le portrait (allié ou ennemi).
func is_flee_logo_visible(id: String) -> bool:
	var slot: _CombatantSlot = _slots.get(id) as _CombatantSlot
	if slot == null:
		return false
	return slot.is_flee_logo_visible()


## Logo « mort » visible sur le portrait (allié ou ennemi).
func is_death_logo_visible(id: String) -> bool:
	var slot: _CombatantSlot = _slots.get(id) as _CombatantSlot
	if slot == null:
		return false
	return slot.is_death_logo_visible()


func _ensure_vfx() -> void:
	if _vfx == null:
		_vfx = _CombatVfxController.new()
		_vfx.name = "CombatVfxController"
	if is_inside_tree() and _vfx.get_parent() != self:
		if _vfx.get_parent() != null:
			_vfx.get_parent().remove_child(_vfx)
		add_child(_vfx)
	_vfx.setup(self, _fx_layer)


## RM-144 — chemin VFX d'attaque pour une classe (normalisée ; fallback étincelle).
func attack_vfx_path_for_class(classe: String) -> String:
	_ensure_vfx()
	return _vfx.attack_vfx_path_for_class(classe)


## RM-151 — dossier frames (5 PNG) pour un PNG VFX statique.
func vfx_frames_dir_for_png(png_path: String) -> String:
	_ensure_vfx()
	return _vfx.vfx_frames_dir_for_png(png_path)


## Séquence lisible : _02 tenue puis _03 en fin. Jamais _00/_01/_04 (transparentes).
## Cadence _dur(VFX_FRAME_STEP) ; extra sur _02 ; si trop long, on comprime.
func _start_vfx_frame_sequence(node: Sprite2D, frames: Array, total_dur: float) -> void:
	_ensure_vfx()
	_vfx._start_vfx_frame_sequence(node, frames, total_dur)


## RM-144 — VFX bouclier de blocage visible (optionnellement pour une cible).
func is_block_shield_vfx_visible(id: String = "") -> bool:
	_ensure_vfx()
	return _vfx.is_block_shield_vfx_visible(id)


## RM-147 — VFX d'esquive visible (optionnellement pour une cible).
func is_dodge_vfx_visible(id: String = "") -> bool:
	_ensure_vfx()
	return _vfx.is_dodge_vfx_visible(id)


## RM-149 — VFX impact de dague Assassin visible (optionnellement pour une cible).
func is_impact_dagger_vfx_visible(id: String = "") -> bool:
	_ensure_vfx()
	return _vfx.is_impact_dagger_vfx_visible(id)


## RM-153 — VFX d'impact générique (classes non-assassin).
func is_impact_hit_vfx_visible(id: String = "") -> bool:
	_ensure_vfx()
	return _vfx.is_impact_hit_vfx_visible(id)


func get_aggro_segments(team: String) -> Array:
	var segs: Array = _enemy_segments if team == "enemy" else _ally_segments
	var out: Array = []
	for seg in segs:
		var sd: Dictionary = seg as Dictionary
		out.append({
			"id": str(sd.get("id", "")),
			"ratio_start": float(sd.get("ratio_start", 0.0)),
			"ratio_end": float(sd.get("ratio_end", 1.0)),
			"color": sd.get("color", Color(0.6, 0.6, 0.62, 1)),
			"class_key": str(sd.get("class_key", sd.get("classe", ""))),
		})
	return out


func get_cursor_ratio(team: String) -> float:
	if team == "enemy":
		return _enemy_cursor_ratio
	return _ally_cursor_ratio


func get_banner_text() -> String:
	## Titre central non affiché (v5g) ; non vide tant que l'écran de fin est visible.
	## L'intro « Combat » réutilise la bannière : ne pas la confondre avec la fin.
	if _banner == null or not _banner.visible:
		return ""
	if _presentation_mode == "intro" or _intro_active:
		return ""
	if _banner_label != null and _banner_label.text != "":
		return _banner_label.text
	return "end"


func is_intro_visible() -> bool:
	return _intro_active and _banner != null and _banner.visible and _presentation_mode == "intro"


func get_intro_title_text() -> String:
	if _intro_title != null:
		return _intro_title.text
	return ""


## État du triangle « joué ce round » : "ready" | "used" | "hidden" | "" (inconnu).
func get_turn_badge_state(id: String) -> String:
	if not _slots.has(id):
		return ""
	return str(_turn_badge_states.get(id, ""))


## Évite l'identifiant autoload au parse : les tests `--script` préchargent
## parfois ce script avant l'enregistrement de MusicManager.
func _combat_music_call(method: String) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var mm: Node = tree.root.get_node_or_null("MusicManager")
	if mm != null and mm.has_method(method):
		mm.call(method)


func start_combat(result: Dictionary) -> void:
	_ensure_built()
	_load_badge_textures()
	_result = result.duplicate(true)
	_cancel_auto = false
	_finished = false
	_playing = true
	_ally_hp_restored = false
	_ally_bonus_restored = false
	_turn_badge_states.clear()
	_flat_actions.clear()
	current_action_index = 0
	current_round = 0
	_enemy_cursor_ratio = 0.0
	_ally_cursor_ratio = 0.0
	_banner.visible = false
	_end_intro_played = false
	_intro_active = false
	_intro_cancelled = false
	_presentation_mode = ""
	_intro_gen += 1
	_end_initial_stamina.clear()
	_portrait_size = _resolve_portrait_size()
	_capture_end_initial_stamina()
	_build_combatants()
	_build_action_queue()
	_refresh_base_bars()
	_hide_aggro_bars()
	_capture_ally_hp_bars()
	_capture_ally_bonus_badges()
	_sync_all_ally_hp_bars(false)
	_relayout_chrome()
	visible = true
	_combat_music_call("play_combat_music")
	if _should_play_combat_intro():
		_show_presentation_banner("intro")
	_sync_skip_button()
	call_deferred("_deferred_relayout_and_play")


func _deferred_relayout_and_play() -> void:
	_relayout_chrome()
	await get_tree().process_frame
	_relayout_chrome()
	await get_tree().process_frame
	_relayout_chrome()
	## skip_to_end juste après start_combat : ne pas relancer l'anim ni masquer la bannière.
	if _finished:
		return
	if _cancel_auto:
		if _intro_active:
			_abort_intro_restore_combat()
		return
	if _intro_active:
		await _run_combat_intro_hold_and_fade()
		if _finished or _intro_cancelled:
			return
		if _cancel_auto:
			_abort_intro_restore_combat()
			return
		_hide_intro_and_restore_combat()
	if _cancel_auto or _finished:
		return
	_auto_play()


func skip_to_end() -> void:
	_cancel_auto = true
	_abort_intro_for_skip()
	_kill_tweens()
	_hide_aggro_bars()
	_clear_attack_vfx()
	while current_action_index < _flat_actions.size():
		_apply_action_instant((_flat_actions[current_action_index] as Dictionary)["action"] as Dictionary)
		current_action_index += 1
	_show_end_banner()
	_sync_skip_button()


func set_skip_anchor_rect(rect: Rect2) -> void:
	_skip_anchor_rect = rect
	_sync_skip_button()


func refresh_skip_button() -> void:
	_sync_skip_button()


func step_once() -> bool:
	_cancel_auto = true
	_abort_intro_for_skip()
	if not _finished:
		_restore_combat_chrome_after_intro()
	_kill_tweens()
	_hide_aggro_bars()
	_clear_attack_vfx()
	if current_action_index >= _flat_actions.size():
		if not _finished:
			_show_end_banner()
		return false
	var entry: Dictionary = _flat_actions[current_action_index] as Dictionary
	current_round = int(entry.get("round", current_round))
	_update_round_label()
	_apply_action_instant(entry["action"] as Dictionary)
	current_action_index += 1
	if current_action_index >= _flat_actions.size():
		_show_end_banner()
		return false
	return true


func _ensure_built() -> void:
	if _veil != null:
		return
	name = "CombatOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = Z_OVERLAY
	visible = false
	_portrait_size = PortraitCrop.slot_size()

	_veil = ColorRect.new()
	_veil.name = "Veil"
	_veil.color = Color(0.02, 0.02, 0.04, VEIL_ALPHA)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)

	_combat_root = VBoxContainer.new()
	_combat_root.name = "CombatRoot"
	_combat_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat_root.offset_top = TOP_MARGIN
	_combat_root.offset_bottom = -8.0
	_combat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_root.add_theme_constant_override("separation", 0)
	add_child(_combat_root)

	## Round au-dessus des portraits ennemis (sous le titre du lieu).
	_round_label = Label.new()
	_round_label.name = "RoundLabel"
	_round_label.text = "Round 0 / 6"
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_label.add_theme_color_override("font_color", COLOR_MUTED)
	_round_label.add_theme_font_size_override("font_size", 14)
	_round_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_round_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combat_root.add_child(_round_label)

	var round_gap := Control.new()
	round_gap.name = "RoundGap"
	round_gap.custom_minimum_size = Vector2(0, ROUND_LABEL_GAP)
	round_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_root.add_child(round_gap)

	_enemy_row = HBoxContainer.new()
	_enemy_row.name = "EnemyRow"
	_enemy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_enemy_row.add_theme_constant_override("separation", 18)
	_enemy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_root.add_child(_enemy_row)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_root.add_child(spacer)

	## Barres d'aggro en absolu : même X / largeur, centrées (brèves avant frappe).
	_enemy_bar = _AggroBar.new()
	_enemy_bar.name = "EnemyAggroBar"
	_enemy_bar.custom_minimum_size = Vector2(400, AGGRO_BAR_HEIGHT)
	_enemy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_bar.visible = false
	add_child(_enemy_bar)

	_ally_bar = _AggroBar.new()
	_ally_bar.name = "AllyAggroBar"
	_ally_bar.custom_minimum_size = Vector2(400, AGGRO_BAR_HEIGHT)
	_ally_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_bar.visible = false
	add_child(_ally_bar)

	_ally_chrome = Control.new()
	_ally_chrome.name = "AllyChrome"
	_ally_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ally_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ally_chrome)

	_fx_layer = Control.new()
	_fx_layer.name = "FxLayer"
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx_layer)
	_ensure_vfx()

	_banner = Control.new()
	_banner.name = "EndBanner"
	_banner.visible = false
	_banner.z_index = 8
	_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_banner)

	var banner_veil := ColorRect.new()
	banner_veil.name = "EndVeil"
	banner_veil.color = Color(0.02, 0.02, 0.04, 0.72)
	banner_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(banner_veil)

	_banner_bottom_veil = ColorRect.new()
	_banner_bottom_veil.name = "EndBottomVeil"
	_banner_bottom_veil.color = Color(0.02, 0.02, 0.04, 0.38)
	_banner_bottom_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(_banner_bottom_veil)

	## Titre conservé hors affichage pour get_banner_text / détection de fin.
	_banner_label = Label.new()
	_banner_label.name = "BannerLabel"
	_banner_label.visible = false
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(_banner_label)

	_intro_title = Label.new()
	_intro_title.name = "IntroTitle"
	_intro_title.text = INTRO_TITLE
	_intro_title.visible = false
	_intro_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_intro_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_title.z_index = 5
	_intro_title.add_theme_color_override("font_color", COLOR_GOLD)
	_intro_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	_intro_title.add_theme_constant_override("shadow_offset_x", 2)
	_intro_title.add_theme_constant_override("shadow_offset_y", 2)
	_banner.add_child(_intro_title)

	_banner_enemy_host = Control.new()
	_banner_enemy_host.name = "EnemyRowHost"
	_banner_enemy_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_enemy_host.z_index = 2
	_banner.add_child(_banner_enemy_host)

	_banner_enemy_row = HBoxContainer.new()
	_banner_enemy_row.name = "EnemySlots"
	_banner_enemy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_enemy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_enemy_host.add_child(_banner_enemy_row)

	_banner_ally_host = Control.new()
	_banner_ally_host.name = "AllyRowHost"
	_banner_ally_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_ally_host.z_index = 4
	_banner.add_child(_banner_ally_host)

	_banner_ally_row = HBoxContainer.new()
	_banner_ally_row.name = "AllySlots"
	_banner_ally_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_ally_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_ally_host.add_child(_banner_ally_row)

	_banner_global_rewards = HBoxContainer.new()
	_banner_global_rewards.name = "GlobalRewards"
	_banner_global_rewards.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_global_rewards.add_theme_constant_override("separation", 10)
	_banner_global_rewards.visible = false
	_banner_global_rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_global_rewards.z_index = 5
	_banner.add_child(_banner_global_rewards)

	_banner_combat_rewards = VBoxContainer.new()
	_banner_combat_rewards.name = "CombatRewards"
	_banner_combat_rewards.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_combat_rewards.add_theme_constant_override("separation", 4)
	_banner_combat_rewards.visible = false
	_banner_combat_rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_combat_rewards.z_index = 5
	_banner.add_child(_banner_combat_rewards)

	_continue_host = Control.new()
	_continue_host.name = "ContinueHost"
	_continue_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_host.z_index = 6
	_banner.add_child(_continue_host)

	_continue_btn = Button.new()
	_continue_btn.name = "ContinueButton"
	_continue_btn.text = "Continue"
	_continue_btn.custom_minimum_size = Vector2(CONTINUE_BTN_W, CONTINUE_BTN_H)
	_continue_btn.focus_mode = Control.FOCUS_NONE
	_continue_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_continue_button(1.0)
	_continue_btn.pressed.connect(_on_continue_pressed)
	_continue_host.add_child(_continue_btn)

	_continue_frame = SystemFrameScript.new()
	_continue_frame.name = "SystemFrame"
	_continue_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_continue_host.add_child(_continue_frame)

	_skip_btn = Button.new()
	_skip_btn.name = "SkipCombatButton"
	_skip_btn.text = "Skip"
	_skip_btn.visible = false
	_skip_btn.custom_minimum_size = Vector2(SKIP_BTN_W, SKIP_BTN_H)
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_skip_btn.z_index = SKIP_BTN_Z
	_style_skip_button()
	_skip_btn.pressed.connect(_on_skip_combat_pressed)
	add_child(_skip_btn)

	resized.connect(_on_resized)
	_bind_skip_viewport_watch()
	call_deferred("_on_resized")


func _on_resized() -> void:
	_portrait_size = _resolve_portrait_size()
	_relayout_chrome()


func _relayout_chrome() -> void:
	_sync_ally_overlays()
	_layout_aggro_bars()
	_update_veil_hole()
	if _banner != null and _banner.visible:
		_layout_end_banner(false)
	_sync_skip_button()


func _resolve_portrait_size() -> Vector2:
	for id in ally_anchors.keys():
		var node: Variant = ally_anchors[id]
		if is_instance_valid(node) and node is Control:
			var gr: Rect2 = (node as Control).get_global_rect()
			if gr.size.x > 1.0 and gr.size.y > 1.0:
				return gr.size
	return PortraitCrop.slot_size()


func _ally_rect_local(id: String) -> Rect2:
	var node: Variant = ally_anchors.get(id)
	if is_instance_valid(node) and node is Control:
		var gr: Rect2 = (node as Control).get_global_rect()
		if gr.size.x > 1.0 and gr.size.y > 1.0:
			var tl: Vector2 = get_global_transform().affine_inverse() * gr.position
			return Rect2(tl, gr.size)
	## Repli sûr : bas centré, 96×96.
	var sz: Vector2 = PortraitCrop.slot_size()
	var fallback_ids: Array = []
	for sid in _slots.keys():
		var sl: _CombatantSlot = _slots[sid] as _CombatantSlot
		if sl != null and sl.team == "ally":
			fallback_ids.append(sid)
	fallback_ids.sort()
	var idx: int = fallback_ids.find(id)
	if idx < 0:
		idx = 0
	var n: int = maxi(1, fallback_ids.size())
	var gap: float = 18.0
	var total_w: float = float(n) * sz.x + float(n - 1) * gap
	var start_x: float = size.x * 0.5 - total_w * 0.5
	var x: float = start_x + float(idx) * (sz.x + gap)
	var y: float = size.y - sz.y - 24.0
	return Rect2(Vector2(x, y), sz)


func _ally_union_rect_local() -> Rect2:
	var first := true
	var union := Rect2()
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot == null or slot.team != "ally":
			continue
		var r: Rect2 = _ally_rect_local(id)
		if first:
			union = r
			first = false
		else:
			union = union.merge(r)
	if first:
		var sz: Vector2 = PortraitCrop.slot_size()
		return Rect2(Vector2(size.x * 0.5 - sz.x * 0.5, size.y - sz.y - 24.0), sz)
	return union


## Largeur commune des deux barres (formule + rangée alliée si plus large).
func _common_aggro_bar_width() -> float:
	var w: float = maxf(AGGRO_BAR_MIN_WIDTH, size.x * AGGRO_BAR_WIDTH_RATIO)
	var union: Rect2 = _ally_union_rect_local()
	if union.size.x > w:
		w = union.size.x
	return w


## Les deux barres : même X gauche et même largeur, centrées sur l'overlay.
## Hauteur 7,5 px centrée sur l'ancien emplacement 15 px (+ AGGRO_BAR_CENTER_NUDGE).
func _layout_aggro_bars() -> void:
	var w: float = _common_aggro_bar_width()
	var x: float = size.x * 0.5 - w * 0.5
	if _enemy_bar != null:
		var enemy_y: float = _enemy_bar_y() + AGGRO_BAR_CENTER_NUDGE
		_enemy_bar.custom_minimum_size = Vector2(w, AGGRO_BAR_HEIGHT)
		_enemy_bar.size = Vector2(w, AGGRO_BAR_HEIGHT)
		_enemy_bar.position = Vector2(x, enemy_y)
	if _ally_bar != null:
		var union: Rect2 = _ally_union_rect_local()
		_ally_bar.custom_minimum_size = Vector2(w, AGGRO_BAR_HEIGHT)
		_ally_bar.size = Vector2(w, AGGRO_BAR_HEIGHT)
		_ally_bar.position = Vector2(
			x,
			union.position.y - ALLY_BAR_GAP - AGGRO_BAR_HEIGHT - AGGRO_BAR_CENTER_NUDGE
		)


func _enemy_bar_y() -> float:
	if _enemy_row == null or not is_instance_valid(_enemy_row):
		return TOP_MARGIN + 40.0 + ENEMY_BAR_GAP
	var bottom := 0.0
	var any := false
	for ch in _enemy_row.get_children():
		if ch is Control:
			var c: Control = ch as Control
			if c.size.y < 1.0:
				continue
			## Position locale à l'overlay.
			var local_pos: Vector2 = get_global_transform().affine_inverse() * c.global_position
			bottom = maxf(bottom, local_pos.y + c.size.y)
			any = true
	if not any:
		## Repli : bas de la rangée dans le VBox.
		var row_local: Vector2 = get_global_transform().affine_inverse() * _enemy_row.global_position
		bottom = row_local.y + maxf(_enemy_row.size.y, _portrait_size.y)
	return bottom + ENEMY_BAR_GAP


## Alias conservé (appels / tests) → layout commun des deux barres.
func _layout_ally_bar() -> void:
	_layout_aggro_bars()


func _update_veil_hole() -> void:
	if _veil == null:
		return
	## Voile plein sauf la bande des portraits alliés (trou bas).
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var union: Rect2 = _ally_union_rect_local()
	var hole_top: float = maxf(0.0, union.position.y - ALLY_BAR_GAP - 4.0)
	## Si des alliés existent, on coupe le bas du voile pour laisser les portraits lisibles.
	var has_ally := false
	for id in _slots.keys():
		var sl: _CombatantSlot = _slots[id] as _CombatantSlot
		if sl != null and sl.team == "ally":
			has_ally = true
			break
	if has_ally and size.y > 1.0:
		_veil.offset_bottom = -(size.y - hole_top)
	else:
		_veil.offset_bottom = 0.0


func _find_anchor_hp_bar(anchor: Node) -> ProgressBar:
	if anchor == null or not is_instance_valid(anchor):
		return null
	if anchor.get("hp_bar") is ProgressBar:
		return anchor.get("hp_bar") as ProgressBar
	var by_unique: ProgressBar = anchor.get_node_or_null("%HpBar") as ProgressBar
	if by_unique != null:
		return by_unique
	return anchor.find_child("HpBar", true, false) as ProgressBar


func _capture_ally_hp_bars() -> void:
	_kill_hp_tweens()
	_ally_hp_backup.clear()
	_ally_hp_restored = false
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot == null or slot.team != "ally":
			continue
		var anchor: Variant = ally_anchors.get(id)
		if not (anchor is Control):
			continue
		var hp_bar: ProgressBar = _find_anchor_hp_bar(anchor as Node)
		if hp_bar == null:
			continue
		_ally_hp_backup[id] = {
			"value": hp_bar.value,
			"min_value": hp_bar.min_value,
			"max_value": hp_bar.max_value,
			"visible": hp_bar.visible,
		}
		var initial_ratio: float = PortraitStatBars.ratio(float(slot.hp), float(maxi(1, slot.max_hp)))
		PortraitStatBars.set_combat_baseline(hp_bar, initial_ratio)


func _restore_ally_hp_bars() -> void:
	if _ally_hp_restored:
		return
	_ally_hp_restored = true
	_kill_hp_tweens()
	for id in _ally_hp_backup.keys():
		var anchor: Variant = ally_anchors.get(id)
		if not (anchor is Control):
			continue
		var hp_bar: ProgressBar = _find_anchor_hp_bar(anchor as Node)
		if hp_bar == null:
			continue
		var bak: Dictionary = _ally_hp_backup[id] as Dictionary
		hp_bar.min_value = float(bak.get("min_value", 0.0))
		hp_bar.max_value = float(bak.get("max_value", 1.0))
		hp_bar.value = float(bak.get("value", 0.0))
		hp_bar.visible = bool(bak.get("visible", true))
		PortraitStatBars.clear_combat_baseline(hp_bar)
	_ally_hp_backup.clear()


func _kill_hp_tweens() -> void:
	for id in _hp_tweens.keys():
		var tw: Variant = _hp_tweens[id]
		if tw is Tween and is_instance_valid(tw):
			(tw as Tween).kill()
	_hp_tweens.clear()


func _sync_all_ally_hp_bars(animate: bool) -> void:
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot == null or slot.team != "ally":
			continue
		_drive_ally_hp_bar(id, slot.hp, slot.max_hp, animate)


func _drive_ally_hp_bar(id: String, hp: int, max_hp: int, animate: bool) -> void:
	if not _ally_hp_backup.has(id):
		return
	var anchor: Variant = ally_anchors.get(id)
	if not (anchor is Control):
		return
	var hp_bar: ProgressBar = _find_anchor_hp_bar(anchor as Node)
	if hp_bar == null:
		return
	## PortraitStatBars : max_value = 1.0, value = ratio.
	hp_bar.min_value = 0.0
	hp_bar.max_value = 1.0
	hp_bar.visible = true
	var target: float = PortraitStatBars.ratio(float(hp), float(maxi(1, max_hp)))
	if _hp_tweens.has(id):
		var old: Variant = _hp_tweens[id]
		if old is Tween and is_instance_valid(old):
			(old as Tween).kill()
		_hp_tweens.erase(id)
	if animate and _dur(T_HP_TWEEN) > 0.0:
		var tw := create_tween()
		_hp_tweens[id] = tw
		_active_tweens.append(tw)
		tw.tween_property(hp_bar, "value", target, _dur(T_HP_TWEEN))
	else:
		hp_bar.value = target


func _build_combatants() -> void:
	for child in _enemy_row.get_children():
		child.queue_free()
	for child in _ally_chrome.get_children():
		child.queue_free()
	_slots.clear()
	_base_aggro.clear()
	_id_to_classe.clear()
	var initial: Array = _result.get("initial_combatants", []) as Array
	for snap in initial:
		var sd: Dictionary = snap as Dictionary
		var id: String = str(sd.get("id", ""))
		if id == "":
			continue
		_base_aggro[id] = float(sd.get("aggro", 0.0))
		var classe: String = str(sd.get("classe", sd.get("hero_class", "")))
		_id_to_classe[id] = classe
		var slot := _CombatantSlot.new()
		var team: String = str(sd.get("team", ""))
		if team == "enemy":
			slot.setup_enemy(sd, _portrait_size)
			_slots[id] = slot
			_enemy_row.add_child(slot)
		else:
			slot.setup_ally(sd)
			_slots[id] = slot
			_ally_chrome.add_child(slot)
	_sync_ally_overlays()


func _sync_ally_overlays() -> void:
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot == null or slot.team != "ally":
			continue
		slot.apply_anchor_rect(_ally_rect_local(id))


func _build_action_queue() -> void:
	_flat_actions.clear()
	var rounds: Array = _result.get("rounds", []) as Array
	for rd in rounds:
		var rdict: Dictionary = rd as Dictionary
		var rnum: int = int(rdict.get("round", 0))
		_flat_actions.append({
			"round": rnum,
			"action": {"kind": "_round_start", "round": rnum},
		})
		for act in rdict.get("actions", []) as Array:
			_flat_actions.append({"round": rnum, "action": act})


func _refresh_base_bars() -> void:
	_set_team_segments("enemy", _base_segments_for_team("enemy"))
	_set_team_segments("ally", _base_segments_for_team("ally"))


func _set_team_segments(team: String, segs: Array) -> void:
	if team == "enemy":
		_enemy_segments = segs.duplicate(true)
		if _enemy_bar != null:
			_enemy_bar.set_segments(_enemy_segments)
	else:
		_ally_segments = segs.duplicate(true)
		if _ally_bar != null:
			_ally_bar.set_segments(_ally_segments)


func _hide_aggro_bars() -> void:
	for bar in [_enemy_bar, _ally_bar]:
		if bar == null or not is_instance_valid(bar):
			continue
		bar.visible = false
		bar.modulate = Color(1, 1, 1, 1)
		bar.hide_roll_node()


func _aggro_bar_for_team(team: String) -> _AggroBar:
	return _ally_bar if team == "ally" else _enemy_bar


func _animate_aggro_brief(team: String, segs: Array, roll_ratio: float) -> void:
	_set_team_segments(team, segs)
	_set_cursor_ratio(team, roll_ratio)
	_layout_aggro_bars()
	var show_bar: _AggroBar = _aggro_bar_for_team(team)
	var hide_bar: _AggroBar = _aggro_bar_for_team("ally" if team == "enemy" else "enemy")
	if hide_bar != null:
		hide_bar.visible = false
		hide_bar.hide_roll_node()
	if show_bar == null:
		return
	show_bar.visible = true
	show_bar.modulate = Color(1, 1, 1, 0)
	show_bar.prepare_roll_node_hidden()

	var tw_in := create_tween()
	_active_tweens.append(tw_in)
	tw_in.tween_property(show_bar, "modulate:a", 1.0, _dur(T_AGGRO_BAR_IN))
	await tw_in.finished
	if _cancel_auto:
		_hide_aggro_bars()
		return

	var tw_node := create_tween()
	_active_tweens.append(tw_node)
	show_bar.fade_roll_node_in(tw_node, _dur(T_AGGRO_NODE_IN))
	await tw_node.finished
	if _cancel_auto:
		_hide_aggro_bars()
		return

	await _wait(_dur(T_AGGRO_BAR_HOLD))
	if _cancel_auto:
		_hide_aggro_bars()
		return

	var tw_out := create_tween()
	_active_tweens.append(tw_out)
	tw_out.set_parallel(true)
	tw_out.tween_property(show_bar, "modulate:a", 0.0, _dur(T_AGGRO_BAR_OUT))
	show_bar.fade_roll_node_out(tw_out, _dur(T_AGGRO_BAR_OUT))
	await tw_out.finished
	_hide_aggro_bars()


## Couleur barre d'aggro seule (RM-181) : tank plus foncé pour le distinguer du turquoise mage.
## Ne pas utiliser pour les projectiles ni ailleurs — CLASS_COLORS reste inchangé.
static func aggro_bar_class_color(classe: String) -> Color:
	var key: String = str(classe).strip_edges().to_lower()
	if key == "tank":
		return Color(0.12, 0.27, 0.60, 1.0)
	return HeroSheetContentLib.class_color(classe)


func _segment_color_for(id: String, rank: int) -> Color:
	var class_key: String = str(_id_to_classe.get(id, ""))
	var col: Color = aggro_bar_class_color(class_key)
	## Légère variation de luminosité (±8 %) par rang pour distinguer mêmes classes.
	var factor: float = 1.0 + (0.08 if (rank % 2) == 0 else -0.08)
	return Color(
		clampf(col.r * factor, 0.0, 1.0),
		clampf(col.g * factor, 0.0, 1.0),
		clampf(col.b * factor, 0.0, 1.0),
		col.a
	)


func _base_segments_for_team(team: String) -> Array:
	var entries: Array = []
	var total: float = 0.0
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot.team != team:
			continue
		if not slot.is_active_for_aggro():
			continue
		var w: float = maxf(0.0, float(_base_aggro.get(id, 0.0)))
		entries.append({"id": id, "name": slot.display_name, "weight": w})
		total += w
	var segs: Array = []
	var n: int = entries.size()
	if n == 0:
		return segs
	var cumul: float = 0.0
	for i in range(n):
		var e: Dictionary = entries[i] as Dictionary
		var start_r: float
		var end_r: float
		if total <= 0.0:
			start_r = float(i) / float(n)
			end_r = float(i + 1) / float(n)
		else:
			start_r = cumul / total
			cumul += float(e["weight"])
			end_r = cumul / total
		var sid: String = str(e["id"])
		var class_key: String = str(_id_to_classe.get(sid, ""))
		segs.append({
			"id": sid,
			"name": e["name"],
			"weight": e["weight"],
			"ratio_start": start_r,
			"ratio_end": end_r,
			"start_ratio": start_r,
			"end_ratio": end_r,
			"class_key": class_key,
			"classe": class_key,
			"color": _segment_color_for(sid, i),
			"rank": i,
		})
	return segs


func _segments_from_action(raw: Array) -> Array:
	var out: Array = []
	for i in range(raw.size()):
		var sd: Dictionary = raw[i] as Dictionary
		var sr: float = float(sd.get("start_ratio", sd.get("ratio_start", 0.0)))
		var er: float = float(sd.get("end_ratio", sd.get("ratio_end", 1.0)))
		var sid: String = str(sd.get("id", ""))
		var class_key: String = str(_id_to_classe.get(sid, sd.get("classe", sd.get("class_key", ""))))
		out.append({
			"id": sid,
			"name": str(sd.get("name", "")),
			"weight": float(sd.get("weight", 0.0)),
			"ratio_start": sr,
			"ratio_end": er,
			"start_ratio": sr,
			"end_ratio": er,
			"class_key": class_key,
			"classe": class_key,
			"color": _segment_color_for(sid, i),
			"rank": i,
		})
	return out


func _dur(base_sec: float) -> float:
	var spd: float = maxf(0.001, playback_speed)
	return maxf(0.0, base_sec / spd)


func _auto_play() -> void:
	if _cancel_auto:
		return
	while current_action_index < _flat_actions.size():
		if _cancel_auto:
			return
		var entry: Dictionary = _flat_actions[current_action_index] as Dictionary
		current_round = int(entry.get("round", current_round))
		await _play_action_animated(entry["action"] as Dictionary)
		if _cancel_auto:
			return
		current_action_index += 1
	_show_end_banner()


func _play_action_animated(action: Dictionary) -> void:
	var kind: String = str(action.get("kind", ""))
	match kind:
		"_round_start":
			current_round = int(action.get("round", current_round))
			_update_round_label()
			_reactivate_shields()
			_reset_turn_badges_for_round()
			await _wait(_dur(T_BETWEEN_ROUNDS))
		"stunned_skip":
			var sid_s: String = str(action.get("actor", ""))
			_highlight(sid_s, true)
			_spawn_float(sid_s, "Stunned", COLOR_GOLD)
			var slot_s: _CombatantSlot = _slots.get(sid_s) as _CombatantSlot
			if slot_s != null:
				slot_s.set_stunned(true)
			_mark_turn_badge_played(sid_s)
			await _wait(_dur(T_STUNNED))
			_highlight(sid_s, false)
		"flee":
			await _animate_flee(action)
		"no_target":
			var sid_n: String = str(action.get("actor", ""))
			_highlight(sid_n, true)
			_spawn_float(sid_n, "No target", COLOR_MUTED)
			_mark_turn_badge_played(sid_n)
			await _wait(_dur(T_NO_TARGET))
			_highlight(sid_n, false)
		"strike":
			await _animate_strike(action)
		_:
			await _wait(_dur(0.05))


func _apply_action_instant(action: Dictionary) -> void:
	var kind: String = str(action.get("kind", ""))
	match kind:
		"_round_start":
			current_round = int(action.get("round", current_round))
			_update_round_label()
			_reactivate_shields()
			_reset_turn_badges_for_round()
		"stunned_skip":
			var sid: String = str(action.get("actor", ""))
			var slot_s: _CombatantSlot = _slots.get(sid) as _CombatantSlot
			if slot_s != null:
				slot_s.set_stunned(true)
			_mark_turn_badge_played(sid)
		"flee":
			_apply_flee(action)
		"no_target":
			_mark_turn_badge_played(str(action.get("actor", "")))
		"strike":
			_apply_strike_instant(action)
		_:
			pass


func _animate_flee(action: Dictionary) -> void:
	var id: String = str(action.get("actor", ""))
	_highlight(id, true)
	_spawn_float(id, "Fuite !", COLOR_MUTED)
	await _wait(_dur(T_FLEE_TELEGRAPH))
	_apply_flee(action)
	await _wait(_dur(T_FLEE_RESOLVE))
	_highlight(id, false)


func _apply_flee(action: Dictionary) -> void:
	var id: String = str(action.get("actor", ""))
	var slot: _CombatantSlot = _slots.get(id) as _CombatantSlot
	if slot == null:
		return
	slot.set_fled(true)
	## Fuite : badge masqué (plus actif ce round / suivants).
	_set_turn_badge_state(id, "hidden")
	_refresh_base_bars()


func _animate_strike(action: Dictionary) -> void:
	var actor_id: String = str(action.get("actor", ""))
	var target_id: String = str(action.get("target", ""))
	var actor_slot: _CombatantSlot = _slots.get(actor_id) as _CombatantSlot
	var target_slot: _CombatantSlot = _slots.get(target_id) as _CombatantSlot
	if actor_slot == null:
		return

	_sync_ally_overlays()
	_highlight(actor_id, true)

	var opposed_team: String = "ally" if actor_slot.team == "enemy" else "enemy"
	var segs: Array = _segments_from_action(action.get("aggro_segments", []) as Array)
	var roll_ratio: float = float(action.get("aggro_roll_ratio", 0.5))
	## Cible unique (0 ou 1 segment) : pas de barre d'aggro ni délai avant projectile.
	if segs.size() <= 1:
		_hide_aggro_bars()
	else:
		await _animate_aggro_brief(opposed_team, segs, roll_ratio)
		if _cancel_auto:
			_hide_aggro_bars()
			_clear_attack_vfx()
			return

	await _animate_projectile(actor_slot, target_slot)
	if _cancel_auto:
		_clear_attack_vfx()
		return

	var dodged: bool = bool(action.get("dodged", false))
	var actor_class_key: String = Combatant.normalize_class(str(_id_to_classe.get(actor_id, "")))
	var assassin_hit: bool = actor_class_key == "assassin" and not dodged and target_slot != null

	var shield_node: Sprite2D = null
	var dodge_node: Sprite2D = null
	var dagger_node: Sprite2D = null
	var hit_node: Sprite2D = null
	if dodged and target_slot != null:
		dodge_node = _spawn_dodge_vfx(target_slot, actor_slot)
		if dodge_node != null:
			var slide_px: float = 12.0
			if actor_slot != null:
				var ax: float = actor_slot.get_portrait_center_global().x
				var tx: float = target_slot.get_portrait_center_global().x
				if absf(tx - ax) > 1.0:
					slide_px = 12.0 * signf(tx - ax)
			var start_x: float = dodge_node.position.x
			var u: float = float(dodge_node.get_meta("vfx_unit_scale", dodge_node.scale.x))
			var dodge_tw := create_tween()
			_active_tweens.append(dodge_tw)
			dodge_tw.set_parallel(true)
			dodge_tw.tween_property(dodge_node, "modulate:a", 1.0, _dur(0.1))
			dodge_tw.tween_property(dodge_node, "scale", Vector2(u, u) * 1.05, _dur(0.2))
			dodge_tw.tween_property(dodge_node, "position:x", start_x + slide_px, _dur(0.35))
			dodge_tw.set_parallel(false)
			var dodge_fade_delay: float = maxf(0.0, _dur(T_IMPACT) - _dur(0.45))
			if dodge_fade_delay > 0.0:
				dodge_tw.tween_interval(dodge_fade_delay)
			dodge_tw.tween_property(dodge_node, "modulate:a", 0.0, _dur(0.18))
			_start_vfx_frame_sequence(dodge_node, dodge_node.get_meta("vfx_frames", []), _dur(T_IMPACT))
	else:
		if bool(action.get("shield_used", false)) and target_slot != null:
			shield_node = _spawn_block_shield_vfx(target_slot)
			if shield_node != null:
				var su: float = float(shield_node.get_meta("vfx_unit_scale", shield_node.scale.x))
				var shield_tw := create_tween()
				_active_tweens.append(shield_tw)
				shield_tw.set_parallel(false)
				shield_tw.tween_property(shield_node, "scale", Vector2(su, su), _dur(0.12))
				var fade_delay: float = maxf(0.0, _dur(T_IMPACT) - _dur(0.25))
				if fade_delay > 0.0:
					shield_tw.tween_interval(fade_delay)
				shield_tw.tween_property(shield_node, "modulate:a", 0.0, _dur(0.2))
				_start_vfx_frame_sequence(shield_node, shield_node.get_meta("vfx_frames", []), _dur(T_IMPACT))
		if assassin_hit:
			dagger_node = _spawn_impact_dagger_vfx(target_slot)
			if dagger_node != null:
				var du: float = float(dagger_node.get_meta("vfx_unit_scale", dagger_node.scale.x))
				var dagger_tw := create_tween()
				_active_tweens.append(dagger_tw)
				dagger_tw.set_parallel(false)
				dagger_tw.tween_property(dagger_node, "scale", Vector2(du, du) * 1.1, _dur(0.08))
				dagger_tw.tween_property(dagger_node, "scale", Vector2(du, du), _dur(0.06))
				var dagger_fade_delay: float = maxf(0.0, _dur(T_IMPACT) - _dur(0.29))
				if dagger_fade_delay > 0.0:
					dagger_tw.tween_interval(dagger_fade_delay)
				dagger_tw.tween_property(dagger_node, "modulate:a", 0.0, _dur(0.15))
				_start_vfx_frame_sequence(dagger_node, dagger_node.get_meta("vfx_frames", []), _dur(T_IMPACT))
			_start_assassin_hit_reaction(actor_slot, target_slot)
		elif target_slot != null and actor_class_key != "assassin" and CLASS_ATTACK_VFX_PATHS.has(actor_class_key):
			hit_node = _spawn_impact_hit_vfx(target_slot, str(_id_to_classe.get(actor_id, actor_class_key)))
			if hit_node != null:
				var hu: float = float(hit_node.get_meta("vfx_unit_scale", hit_node.scale.x))
				var hit_tw := create_tween()
				_active_tweens.append(hit_tw)
				hit_tw.set_parallel(false)
				hit_tw.tween_property(hit_node, "scale", Vector2(hu, hu) * 1.1, _dur(0.08))
				hit_tw.tween_property(hit_node, "scale", Vector2(hu, hu), _dur(0.06))
				var hit_fade_delay: float = maxf(0.0, _dur(T_IMPACT) - _dur(0.29))
				if hit_fade_delay > 0.0:
					hit_tw.tween_interval(hit_fade_delay)
				hit_tw.tween_property(hit_node, "modulate:a", 0.0, _dur(0.15))
				_start_vfx_frame_sequence(hit_node, hit_node.get_meta("vfx_frames", []), _dur(T_IMPACT))

	_apply_strike_impact(action, target_slot, true, assassin_hit)
	## Flash procédural d'impact (parallèle) sur la cible visible — pas en esquive.
	if not dodged and target_slot != null:
		_spawn_procedural_flash_vfx(target_slot)
	_mark_turn_badge_played(actor_id)
	await _wait(_dur(T_IMPACT))
	if is_instance_valid(shield_node):
		shield_node.queue_free()
	if is_instance_valid(dodge_node):
		dodge_node.queue_free()
	if is_instance_valid(dagger_node):
		dagger_node.queue_free()
	if is_instance_valid(hit_node):
		hit_node.queue_free()
	_restore_all_hit_reactions()
	if _cancel_auto:
		_clear_attack_vfx()
		return

	_refresh_base_bars()
	_highlight(actor_id, false)
	await _wait(_dur(T_STRIKE_TAIL))


func _apply_strike_instant(action: Dictionary) -> void:
	var actor_id: String = str(action.get("actor", ""))
	var target_id: String = str(action.get("target", ""))
	var actor_slot: _CombatantSlot = _slots.get(actor_id) as _CombatantSlot
	var target_slot: _CombatantSlot = _slots.get(target_id) as _CombatantSlot
	if actor_slot == null:
		return
	var opposed_team: String = "ally" if actor_slot.team == "enemy" else "enemy"
	var segs: Array = _segments_from_action(action.get("aggro_segments", []) as Array)
	_set_team_segments(opposed_team, segs)
	var roll_ratio: float = float(action.get("aggro_roll_ratio", 0.5))
	_set_cursor_ratio(opposed_team, roll_ratio)
	_apply_strike_impact(action, target_slot, false)
	_mark_turn_badge_played(actor_id)
	_refresh_base_bars()


func _apply_strike_impact(
	action: Dictionary,
	target_slot: _CombatantSlot,
	animate_hp: bool = false,
	skip_flash: bool = false
) -> void:
	if target_slot == null:
		return
	var dodged: bool = bool(action.get("dodged", false))
	if dodged:
		_spawn_float(target_slot.combatant_id, "Dodge!", COLOR_MUTED)
		return
	var dmg: int = int(action.get("damage", 0))
	_spawn_float(target_slot.combatant_id, "-%d" % dmg, Color(0.95, 0.35, 0.35, 1))
	if not skip_flash:
		target_slot.flash_hit()
	target_slot.set_hp(int(action.get("hp_after", target_slot.hp)))
	if target_slot.team == "ally":
		_drive_ally_hp_bar(target_slot.combatant_id, target_slot.hp, target_slot.max_hp, animate_hp)
	if bool(action.get("shield_used", false)):
		_spawn_float(target_slot.combatant_id, "Shield", COLOR_GOLD)
		target_slot.set_shield_available(false)
	if bool(action.get("shield_ignored_by_assassin", false)):
		_spawn_float(target_slot.combatant_id, "Shield ignored", COLOR_MUTED)
	if bool(action.get("target_stunned", false)):
		target_slot.set_stunned(true)
	if int(action.get("hp_after", 1)) <= 0:
		target_slot.set_defeated(true)
		## Vaincu : badge masqué.
		_set_turn_badge_state(target_slot.combatant_id, "hidden")
		if target_slot.team == "ally":
			_drive_ally_hp_bar(target_slot.combatant_id, 0, target_slot.max_hp, animate_hp)
		_refresh_base_bars()


func _set_cursor_ratio(team: String, ratio: float) -> void:
	if team == "enemy":
		_enemy_cursor_ratio = ratio
		if _enemy_bar != null:
			_enemy_bar.set_cursor_ratio(ratio)
	else:
		_ally_cursor_ratio = ratio
		if _ally_bar != null:
			_ally_bar.set_cursor_ratio(ratio)


func _animate_projectile(
	actor: _CombatantSlot,
	target: _CombatantSlot
) -> void:
	_ensure_vfx()
	await _vfx._animate_projectile(actor, target)


func _spawn_block_shield_vfx(target: _CombatantSlot) -> Sprite2D:
	_ensure_vfx()
	return _vfx._spawn_block_shield_vfx(target)


func _spawn_dodge_vfx(target: _CombatantSlot, _actor: _CombatantSlot = null) -> Sprite2D:
	_ensure_vfx()
	return _vfx._spawn_dodge_vfx(target, _actor)


## RM-149 — impact physique de dague (Assassin), centré sur le portrait cible.
func _spawn_impact_dagger_vfx(target: _CombatantSlot) -> Sprite2D:
	_ensure_vfx()
	return _vfx._spawn_impact_dagger_vfx(target)


## RM-153 — impact générique (classes non-assassin), frames VFX de l'attaquant, ~96 px.
func _spawn_impact_hit_vfx(target: _CombatantSlot, classe: String) -> Sprite2D:
	_ensure_vfx()
	return _vfx._spawn_impact_hit_vfx(target, classe)


## --- VFX procéduraux (scripts/vfx) — ajouts parallèles, jamais awaités -------

func _spawn_procedural_flash_vfx(target: _CombatantSlot) -> void:
	_ensure_vfx()
	_vfx._spawn_procedural_flash_vfx(target)


## RM-149 — flash acier + squash + recul sur le portrait visible ( Assassin, non esquivé ).
func _start_assassin_hit_reaction(actor: _CombatantSlot, target: _CombatantSlot) -> void:
	_ensure_vfx()
	_vfx._start_assassin_hit_reaction(actor, target)


func _restore_all_hit_reactions() -> void:
	_ensure_vfx()
	_vfx._restore_all_hit_reactions()


func _clear_attack_vfx() -> void:
	_ensure_vfx()
	_vfx._clear_attack_vfx()


func _reactivate_shields() -> void:
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot != null and slot.shield_max > 0.0 and slot.is_active_for_aggro():
			slot.set_shield_available(true)


func _update_round_label() -> void:
	if _round_label != null:
		_round_label.text = "Round %d / 6" % current_round


func _highlight(id: String, on: bool) -> void:
	_sync_ally_overlays()
	var slot: _CombatantSlot = _slots.get(id) as _CombatantSlot
	if slot != null:
		slot.set_highlight(on)


func _spawn_float(id: String, text: String, color: Color) -> void:
	_ensure_vfx()
	_vfx._spawn_float(id, text, color)


func _show_end_banner() -> void:
	_abort_intro_for_skip()
	_kill_tweens()
	_clear_attack_vfx()
	_finished = true
	_playing = false
	_show_presentation_banner("end")
	_sync_skip_button()
	playback_finished.emit(_result)


func _should_play_combat_intro() -> bool:
	if _cancel_auto or _finished or _intro_cancelled:
		return false
	return true


func _show_presentation_banner(mode: String) -> void:
	_presentation_mode = mode
	_banner_label.visible = false
	if mode == "intro":
		_intro_active = true
		_intro_cancelled = false
		_banner_label.text = INTRO_TITLE
		if _intro_title != null:
			_intro_title.text = INTRO_TITLE
			_intro_title.visible = true
		_hide_combat_chrome_for_end()
		_populate_end_banner()
		_set_continue_visible(false)
		if _banner_global_rewards != null:
			_banner_global_rewards.visible = false
		if _banner_combat_rewards != null:
			_banner_combat_rewards.visible = false
	else:
		_intro_active = false
		_banner_label.text = _end_banner_title_text()
		if _intro_title != null:
			_intro_title.visible = false
		_hide_combat_chrome_for_end()
		_populate_end_banner()
		_set_continue_visible(true)
		if _continue_frame != null and _continue_frame.has_method("start_fx"):
			_continue_frame.call("start_fx")
			_continue_frame.call("pulse_once", 0.55)
	if _banner != null:
		_banner.modulate = Color(1, 1, 1, 1)
		_banner.visible = true
	_end_intro_played = false
	_layout_end_banner(true)


func _set_continue_visible(on: bool) -> void:
	if _continue_host != null:
		_continue_host.visible = on
	if _continue_btn != null:
		_continue_btn.visible = on
	if _continue_frame != null:
		_continue_frame.visible = on


func _abort_intro_for_skip() -> void:
	_intro_gen += 1
	_intro_cancelled = true
	_intro_active = false
	if _presentation_mode == "intro":
		_presentation_mode = ""
		if _banner != null:
			_banner.visible = false
			_banner.modulate = Color(1, 1, 1, 1)
		if _intro_title != null:
			_intro_title.visible = false
		_set_continue_visible(true)


func _abort_intro_restore_combat() -> void:
	_abort_intro_for_skip()
	_restore_combat_chrome_after_intro()


func _hide_intro_and_restore_combat() -> void:
	_intro_active = false
	_presentation_mode = ""
	if _banner != null:
		_banner.visible = false
		_banner.modulate = Color(1, 1, 1, 1)
	if _intro_title != null:
		_intro_title.visible = false
	_set_continue_visible(true)
	_restore_combat_chrome_after_intro()
	_sync_skip_button()


func _restore_combat_chrome_after_intro() -> void:
	if _finished:
		return
	if _combat_root != null:
		_combat_root.visible = true
	if _ally_chrome != null:
		_ally_chrome.visible = true
	if _veil != null:
		_veil.color = Color(0.02, 0.02, 0.04, VEIL_ALPHA)
	_relayout_chrome()


func _run_combat_intro_hold_and_fade() -> void:
	var gen: int = _intro_gen
	await _wait_intro(_dur(T_INTRO_HOLD), gen)
	if not _intro_still_running(gen):
		return
	await _fade_out_intro(gen)
	if not _intro_still_running(gen):
		return


func _intro_still_running(gen: int) -> bool:
	return gen == _intro_gen and _intro_active and not _intro_cancelled and not _finished and not _cancel_auto


func _wait_intro(sec: float, gen: int) -> void:
	var dur_ms: int = int(round(maxf(0.0, sec) * 1000.0))
	if dur_ms <= 0:
		await get_tree().process_frame
		return
	var start_ms: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_ms < dur_ms:
		if not _intro_still_running(gen):
			return
		await get_tree().process_frame


func _fade_out_intro(gen: int) -> void:
	if _banner == null or not is_instance_valid(_banner):
		return
	var dur: float = _dur(T_INTRO_FADE_OUT)
	if dur <= 0.001:
		_banner.modulate = Color(1, 1, 1, 0)
		return
	var tw := create_tween()
	_active_tweens.append(tw)
	tw.tween_property(_banner, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	while tw.is_valid() and tw.is_running():
		if not _intro_still_running(gen):
			tw.kill()
			return
		await get_tree().process_frame


func _hide_combat_chrome_for_end() -> void:
	if _combat_root != null:
		_combat_root.visible = false
	if _ally_chrome != null:
		_ally_chrome.visible = false
	if _enemy_bar != null:
		_enemy_bar.visible = false
	if _ally_bar != null:
		_ally_bar.visible = false
	if _veil != null:
		_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_veil.offset_bottom = 0.0
		_veil.color = Color(0.02, 0.02, 0.04, 0.82)


func _end_banner_title_text() -> String:
	var reason: String = str(_result.get("end_reason", ""))
	var rounds_played: int = int(_result.get("rounds_played", 0))
	var round_suffix: String = " — Round %d / %d" % [rounds_played, END_MAX_ROUNDS_LABEL]
	match reason:
		"allies_won":
			return "Victory" + round_suffix
		"enemies_won":
			return "Defeat" + round_suffix
		"max_rounds":
			return "Ended at round 6" + round_suffix
		"no_one_left":
			return "No one remains" + round_suffix
		_:
			return reason if reason != "" else "End"


func _populate_end_banner() -> void:
	_clear_container_children(_banner_ally_row)
	_clear_container_children(_banner_enemy_row)
	_clear_container_children(_banner_global_rewards)
	_banner_global_rewards.visible = false
	_clear_container_children(_banner_combat_rewards)
	if _banner_combat_rewards != null:
		_banner_combat_rewards.visible = false

	var intro_mode: bool = _presentation_mode == "intro"
	var initial_by_id: Dictionary = {}
	for snap_v in _result.get("initial_combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var init_snap: Dictionary = snap_v as Dictionary
		var iid: String = str(init_snap.get("id", ""))
		if iid != "":
			initial_by_id[iid] = init_snap

	var combatant_by_id: Dictionary = {}
	for snap_c in _result.get("combatants", []) as Array:
		if typeof(snap_c) != TYPE_DICTIONARY:
			continue
		var cid_snap: Dictionary = snap_c as Dictionary
		var cid: String = str(cid_snap.get("id", ""))
		if cid != "":
			combatant_by_id[cid] = cid_snap

	var allies: Array = []
	var enemies: Array = []
	if intro_mode:
		var intro_src: Array = _result.get("initial_combatants", []) as Array
		if intro_src.is_empty():
			intro_src = _result.get("combatants", []) as Array
		for snap_i in intro_src:
			if typeof(snap_i) != TYPE_DICTIONARY:
				continue
			var intro_snap: Dictionary = _make_intro_combatant_snap(
				snap_i as Dictionary, combatant_by_id
			)
			if str(intro_snap.get("team", "")) == "enemy":
				enemies.append(intro_snap)
			else:
				allies.append(intro_snap)
	else:
		for snap_v in _result.get("combatants", []) as Array:
			if typeof(snap_v) != TYPE_DICTIONARY:
				continue
			var snap: Dictionary = (snap_v as Dictionary).duplicate(true)
			var sid: String = str(snap.get("id", ""))
			if sid != "" and initial_by_id.has(sid):
				var init_d: Dictionary = initial_by_id[sid] as Dictionary
				if not snap.has("portrait_path"):
					snap["portrait_path"] = str(init_d.get("portrait_path", ""))
				snap["initial_hp"] = int(init_d.get("hp", snap.get("hp", 0)))
				if not snap.has("max_hp"):
					snap["max_hp"] = int(init_d.get("max_hp", 1))
				if init_d.has("stamina"):
					snap["initial_stamina"] = int(init_d.get("stamina", 0))
				if init_d.has("croyance") and not snap.has("croyance"):
					snap["croyance"] = init_d.get("croyance")
				if init_d.has("important") and not snap.has("important"):
					snap["important"] = init_d.get("important")
				if init_d.has("affilie") and not snap.has("affilie"):
					snap["affilie"] = init_d.get("affilie")
			else:
				snap["initial_hp"] = int(snap.get("hp", 0))
			if sid != "" and _end_initial_stamina.has(sid) and not snap.has("initial_stamina"):
				snap["initial_stamina"] = int(_end_initial_stamina[sid])
			var team: String = str(snap.get("team", ""))
			if team == "enemy":
				enemies.append(snap)
			else:
				allies.append(snap)

	var rewards_by_id: Dictionary = {}
	var granted_rewards: Array = []
	if not intro_mode:
		var rewards_raw: Variant = _result.get("rewards", null)
		if typeof(rewards_raw) == TYPE_DICTIONARY:
			rewards_by_id = rewards_raw as Dictionary
		elif typeof(rewards_raw) == TYPE_ARRAY:
			granted_rewards = rewards_raw as Array

	for i in range(allies.size()):
		var ally: Dictionary = allies[i] as Dictionary
		var aid: String = str(ally.get("id", ""))
		var ally_rew: Dictionary = {}
		if rewards_by_id.has(aid) and typeof(rewards_by_id[aid]) == TYPE_DICTIONARY:
			ally_rew = rewards_by_id[aid] as Dictionary
		var ally_slot: Control = _make_end_combat_slot(ally, true, ally_rew, "AllySlot%d" % i)
		_banner_ally_row.add_child(ally_slot)
		if not intro_mode:
			_attach_hero_reward_card(ally_slot, ally, granted_rewards)

	for i in range(enemies.size()):
		var enemy: Dictionary = enemies[i] as Dictionary
		var eid: String = str(enemy.get("id", ""))
		var enemy_rew: Dictionary = {}
		if rewards_by_id.has(eid) and typeof(rewards_by_id[eid]) == TYPE_DICTIONARY:
			enemy_rew = rewards_by_id[eid] as Dictionary
		_banner_enemy_row.add_child(_make_end_combat_slot(enemy, false, enemy_rew, "EnemySlot%d" % i))

	if intro_mode:
		return

	var global_raw: Variant = _result.get("global_rewards", null)
	if typeof(global_raw) == TYPE_DICTIONARY:
		var global_rew: Dictionary = global_raw as Dictionary
		var pills: Array = _make_reward_pills(global_rew)
		if not pills.is_empty():
			for pill in pills:
				_banner_global_rewards.add_child(pill as Control)
			_banner_global_rewards.visible = true


func _make_intro_combatant_snap(src: Dictionary, combatant_by_id: Dictionary) -> Dictionary:
	var snap: Dictionary = src.duplicate(true)
	var sid: String = str(snap.get("id", ""))
	var end_snap: Dictionary = {}
	if sid != "" and combatant_by_id.has(sid) and typeof(combatant_by_id[sid]) == TYPE_DICTIONARY:
		end_snap = combatant_by_id[sid] as Dictionary
	var hp0: int = int(snap.get("hp", end_snap.get("hp", 0)))
	snap["hp"] = hp0
	snap["initial_hp"] = hp0
	if not snap.has("max_hp"):
		snap["max_hp"] = int(end_snap.get("max_hp", maxi(1, hp0)))
	if str(snap.get("portrait_path", "")) == "" and end_snap.has("portrait_path"):
		snap["portrait_path"] = str(end_snap.get("portrait_path", ""))
	for key in ["croyance", "important", "affilie", "affiliate", "temporary_affiliate", "affilie_temporaire"]:
		if not snap.has(key) and end_snap.has(key):
			snap[key] = end_snap.get(key)
	snap["fled"] = false
	snap["alive"] = true
	var max_sta: int = 0
	if snap.has("max_stamina"):
		max_sta = int(snap.get("max_stamina", 0))
	elif end_snap.has("max_stamina"):
		max_sta = int(end_snap.get("max_stamina", 0))
	else:
		var hero: Variant = _end_hero_for_id(sid)
		if hero != null and hero.get("max_stamina") != null:
			max_sta = int(hero.get("max_stamina"))
	if max_sta > 0:
		snap["max_stamina"] = max_sta
		var sta0: int = max_sta
		if sid != "" and _end_initial_stamina.has(sid):
			sta0 = int(_end_initial_stamina[sid])
		elif snap.has("stamina"):
			sta0 = int(snap.get("stamina", max_sta))
		elif end_snap.has("stamina") and end_snap.has("stamina_spent"):
			sta0 = int(end_snap.get("stamina", 0)) + int(end_snap.get("stamina_spent", 0))
		snap["stamina"] = clampi(sta0, 0, max_sta)
		snap["initial_stamina"] = int(snap["stamina"])
	return snap


func _clear_container_children(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _make_end_combat_slot(
	snap: Dictionary, is_ally: bool, rewards: Dictionary, node_name: String
) -> Control:
	var scale: float = _end_ui_scale()
	var pw: float = END_PORTRAIT_W * scale
	var ph: float = END_PORTRAIT_H * scale
	var hp_h: float = END_HP_BAR_H * scale
	var sta_h: float = END_STAMINA_BAR_H * scale
	var border: float = maxf(2.0, END_FRAME_BORDER * scale)

	var col := VBoxContainer.new()
	col.name = node_name
	col.add_theme_constant_override("separation", int(round(4.0 * scale)))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_meta("combatant_id", str(snap.get("id", "")))

	var frame := PanelContainer.new()
	frame.name = "PortraitFrame"
	frame.custom_minimum_size = Vector2(pw, ph)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.05, 0.05, 0.07, 1)
	frame_style.border_color = _end_frame_color(snap, is_ally)
	frame_style.set_border_width_all(int(round(border)))
	frame_style.set_content_margin_all(int(round(border)))
	frame.add_theme_stylebox_override("panel", frame_style)
	frame.set_meta("frame_color", frame_style.border_color)
	col.add_child(frame)

	var inner_w: float = pw - border * 2.0
	var inner_h: float = ph - border * 2.0
	var portrait_host := Control.new()
	portrait_host.name = "PortraitHost"
	portrait_host.custom_minimum_size = Vector2(inner_w, inner_h)
	portrait_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(portrait_host)

	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_host.add_child(portrait)
	_apply_end_portrait_texture(portrait, str(snap.get("portrait_path", "")))

	var final_hp: int = int(snap.get("hp", 0))
	var fled: bool = bool(snap.get("fled", false))
	var defeated: bool = final_hp <= 0 or not bool(snap.get("alive", final_hp > 0))
	if defeated or fled:
		portrait.modulate = Color(0.38, 0.38, 0.4, 1)

	if defeated:
		portrait_host.add_child(_make_end_status_logo("DeathLogo", DEATH_ICON, pw))
	elif fled:
		portrait_host.add_child(_make_end_status_logo("FleeLogo", FLEE_ICON, pw))

	var rewards_col := Control.new()
	rewards_col.name = "Rewards"
	rewards_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rewards_col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait_host.add_child(rewards_col)
	var reward_center := CenterContainer.new()
	reward_center.name = "RewardsCenter"
	reward_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reward_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rewards_col.add_child(reward_center)
	var rewards_stack := VBoxContainer.new()
	rewards_stack.name = "RewardsStack"
	rewards_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	rewards_stack.add_theme_constant_override("separation", int(round(4.0 * scale)))
	rewards_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reward_center.add_child(rewards_stack)
	for pill in _make_reward_pills(rewards):
		rewards_stack.add_child(pill as Control)
	if rewards_stack.get_child_count() == 0:
		rewards_col.visible = false

	var max_hp: int = maxi(1, int(snap.get("max_hp", 1)))
	var initial_hp: int = clampi(int(snap.get("initial_hp", final_hp)), 0, max_hp)
	final_hp = clampi(final_hp, 0, max_hp)
	col.add_child(_make_end_energy_bar("HpBar", pw, hp_h, float(final_hp), float(initial_hp), float(max_hp), PortraitStatBars.HP_FILL))

	if is_ally and snap.has("stamina") and snap.has("max_stamina"):
		var max_sta: int = maxi(1, int(snap.get("max_stamina", 1)))
		var sta_end: int = clampi(int(snap.get("stamina", 0)), 0, max_sta)
		var sta_init: int = _end_initial_stamina_for(snap, sta_end, max_sta)
		col.add_child(
			_make_end_energy_bar(
				"StaminaBar", pw, sta_h, float(sta_end), float(sta_init), float(max_sta), PortraitStatBars.STAMINA_FILL
			)
		)
	else:
		var spacer := Control.new()
		spacer.name = "StaminaSpacer"
		spacer.custom_minimum_size = Vector2(pw, sta_h)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(spacer)

	return col


func _make_end_energy_bar(
	bar_name: String, width: float, height: float, remain: float, initial: float, maximum: float, tint: Color
) -> Control:
	var bar: Control = CombatEndEnergyBarScript.new() as Control
	bar.name = bar_name
	bar.custom_minimum_size = Vector2(width, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bar.has_method("configure"):
		bar.call("configure", remain, initial, maximum, tint)
	return bar


func _end_initial_stamina_for(snap: Dictionary, sta_end: int, max_sta: int) -> int:
	if snap.has("initial_stamina"):
		return clampi(int(snap.get("initial_stamina", sta_end)), 0, max_sta)
	var spent: int = 0
	if snap.has("stamina_spent"):
		spent = clampi(int(snap.get("stamina_spent", 0)), 0, max_sta)
	return clampi(sta_end + spent, 0, max_sta)


func _make_end_status_logo(logo_name: String, icon_path: String, portrait_w: float) -> TextureRect:
	var logo := TextureRect.new()
	logo.name = logo_name
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var side: float = clampf(portrait_w * FLEE_LOGO_RATIO, FLEE_LOGO_MIN, FLEE_LOGO_MAX * 1.6)
	logo.custom_minimum_size = Vector2(side, side)
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	logo.offset_left = -side * 0.5
	logo.offset_right = side * 0.5
	logo.offset_top = -side * 0.5
	logo.offset_bottom = side * 0.5
	if ResourceLoader.exists(icon_path):
		logo.texture = load(icon_path) as Texture2D
	return logo


func _apply_end_portrait_texture(portrait: TextureRect, portrait_path: String) -> void:
	## Portraits 2:3 : texture complète du combattant (même chemin que le combat).
	if portrait_path == "" or not ResourceLoader.exists(portrait_path):
		return
	portrait.texture = load(portrait_path) as Texture2D


func _make_reward_pills(rewards: Dictionary) -> Array:
	var out: Array = []
	if rewards.is_empty():
		return out
	var specs := {
		"or": {"icon": END_REWARD_ICON_OR, "tint": END_REWARD_TINT_OR},
		"gemmes": {"icon": END_REWARD_ICON_GEMMES, "tint": END_REWARD_TINT_GEMMES},
		"artefacts": {"icon": END_REWARD_ICON_ARTEFACTS, "tint": END_REWARD_TINT_ARTEFACTS},
		"items": {"icon": END_REWARD_ICON_ITEMS, "tint": END_REWARD_TINT_ITEMS},
	}
	for key in END_REWARD_ORDER:
		if not rewards.has(key):
			continue
		var amount: int = int(rewards.get(key, 0))
		if amount <= 0:
			continue
		var spec: Dictionary = specs[key] as Dictionary
		out.append(_make_reward_pill(key, amount, str(spec["icon"]), spec["tint"] as Color))
	return out


func _make_reward_pill(key: String, amount: int, icon_path: String, tint: Color) -> Control:
	var scale: float = _end_ui_scale()
	var icon_side: float = 28.0 * scale
	var row := HBoxContainer.new()
	row.name = "Reward_%s" % key
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(round(6.0 * scale)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(icon_side, icon_side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = tint
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	row.add_child(icon)

	var qty := Label.new()
	qty.name = "Amount"
	qty.text = "+%d" % amount
	qty.add_theme_color_override("font_color", COLOR_TEXT)
	qty.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	qty.add_theme_constant_override("shadow_offset_x", 1)
	qty.add_theme_constant_override("shadow_offset_y", 1)
	qty.add_theme_font_size_override("font_size", int(round(20.0 * scale)))
	qty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(qty)
	return row


func _end_combatant_can_receive_rewards(snap: Dictionary) -> bool:
	if bool(snap.get("fled", false)):
		return false
	var hp: int = int(snap.get("hp", 0))
	if hp <= 0 or not bool(snap.get("alive", hp > 0)):
		return false
	return true


func _rewards_for_recipient(granted: Array, hero_id: String) -> Array:
	var out: Array = []
	var hid: String = hero_id.strip_edges()
	if hid == "":
		return out
	for entry_v in granted:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_v as Dictionary
		var rec_v: Variant = entry.get("recipient_ids", [])
		if typeof(rec_v) != TYPE_ARRAY:
			continue
		for rid_v in rec_v as Array:
			if str(rid_v) == hid:
				out.append(entry)
				break
	return out


func _attach_hero_reward_card(slot: Control, snap: Dictionary, granted: Array) -> void:
	if slot == null or granted.is_empty():
		return
	if not _end_combatant_can_receive_rewards(snap):
		return
	var mine: Array = _rewards_for_recipient(granted, str(snap.get("id", "")))
	if mine.is_empty():
		return
	## Réutilise Rewards / RewardsCenter / RewardsStack déjà centrés sur le portrait.
	var rewards_col: Control = slot.find_child("Rewards", true, false) as Control
	var rewards_stack: Control = slot.find_child("RewardsStack", true, false) as Control
	if rewards_col == null or rewards_stack == null:
		return
	for entry_v in mine:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var badge: Control = _make_granted_reward_badge(entry_v as Dictionary)
		if badge != null:
			rewards_stack.add_child(badge)
	if rewards_stack.get_child_count() > 0:
		rewards_col.visible = true


func _make_granted_reward_badge(entry: Dictionary) -> Control:
	var kind: String = str(entry.get("type", ""))
	if kind == "gold":
		var amount: int = int(entry.get("amount", 0))
		if amount <= 0:
			return null
		var icon_path: String = str(entry.get("icon_path", "")).strip_edges()
		if icon_path == "":
			icon_path = END_REWARD_ICON_OR
		return _make_reward_pill("or", amount, icon_path, END_REWARD_TINT_OR)
	if kind == "item":
		return _make_item_reward_icon(entry)
	return null


func _make_item_reward_icon(entry: Dictionary) -> Control:
	var scale: float = _end_ui_scale()
	var icon_side: float = 56.0 * scale
	var icon_path: String = _hero_reward_icon_path(entry)
	if str(entry.get("id", "")) == "skeleton_ring":
		icon_path = END_REWARD_ICON_SKELETON_RING
	var icon := TextureRect.new()
	icon.name = "Reward_items"
	icon.custom_minimum_size = Vector2(icon_side, icon_side)
	icon.size = Vector2(icon_side, icon_side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Icône d'item en couleurs : aucune teinte.
	icon.modulate = Color.WHITE
	icon.self_modulate = Color.WHITE
	if icon_path != "" and ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	return icon


func _hero_reward_icon_path(entry: Dictionary) -> String:
	var icon_path: String = str(entry.get("icon_path", "")).strip_edges()
	if str(entry.get("type", "")) == "item" and str(entry.get("id", "")) == "skeleton_ring":
		if icon_path == "" or icon_path == END_REWARD_ICON_ARTEFACTS:
			return END_REWARD_ICON_SKELETON_RING
	return icon_path


func _end_view_size() -> Vector2:
	var s: Vector2 = size
	if s.x < 2.0 or s.y < 2.0:
		return Vector2(1280.0, 720.0)
	return s


func _end_ui_scale() -> float:
	return _end_view_size().x / END_PREVIEW_SIZE.x


func _layout_end_banner(play_intro: bool) -> void:
	if _banner == null or not is_instance_valid(_banner):
		return
	var view: Vector2 = _end_view_size()
	var scale: float = _end_ui_scale()
	var gap: float = END_SLOT_GAP * scale
	var row_off: float = END_ROW_OFFSET * scale
	var pw: float = END_PORTRAIT_W * scale

	if _banner_enemy_row != null:
		_banner_enemy_row.add_theme_constant_override("separation", int(round(gap)))
	if _banner_ally_row != null:
		_banner_ally_row.add_theme_constant_override("separation", int(round(gap)))

	var enemy_n: int = _banner_enemy_row.get_child_count() if _banner_enemy_row != null else 0
	var ally_n: int = _banner_ally_row.get_child_count() if _banner_ally_row != null else 0
	var enemy_slot_h: float = _end_slot_height(scale)
	var ally_slot_h: float = _end_slot_height(scale)
	var enemy_row_w: float = _end_row_width(enemy_n, pw, gap)
	var ally_row_w: float = _end_row_width(ally_n, pw, gap)

	var top_margin: float = 18.0 * scale
	var bottom_margin: float = 6.0 * scale
	var enemy_y: float = top_margin
	var ally_y: float = view.y - ally_slot_h - bottom_margin

	if _banner_enemy_host != null:
		_banner_enemy_host.size = Vector2(enemy_row_w, enemy_slot_h)
		_banner_enemy_host.position = Vector2(
			view.x * 0.5 - enemy_row_w * 0.5 - row_off, enemy_y
		)
	if _banner_enemy_row != null:
		_banner_enemy_row.position = Vector2.ZERO
		_banner_enemy_row.size = Vector2(enemy_row_w, enemy_slot_h)

	if _banner_ally_host != null:
		_banner_ally_host.size = Vector2(ally_row_w, ally_slot_h)
		_banner_ally_host.position = Vector2(
			view.x * 0.5 - ally_row_w * 0.5 + row_off, ally_y
		)
		_banner_ally_host.z_index = 4
	if _banner_ally_row != null:
		_banner_ally_row.position = Vector2.ZERO
		_banner_ally_row.size = Vector2(ally_row_w, ally_slot_h)

	if _banner_bottom_veil != null:
		var veil_h: float = ally_slot_h + 28.0 * scale
		_banner_bottom_veil.position = Vector2(0.0, view.y - veil_h)
		_banner_bottom_veil.size = Vector2(view.x, veil_h)

	var btn_w: float = CONTINUE_BTN_W * scale
	var btn_h: float = CONTINUE_BTN_H * scale
	var enemy_bottom: float = enemy_y + enemy_slot_h
	var mid_y: float = (enemy_bottom + ally_y) * 0.5
	var intro_mode: bool = _presentation_mode == "intro"
	if _continue_host != null:
		_continue_host.size = Vector2(btn_w, btn_h)
		_continue_host.position = Vector2(view.x * 0.5 - btn_w * 0.5, mid_y - btn_h * 0.5)
		_continue_host.visible = not intro_mode
	if _continue_btn != null:
		_continue_btn.position = Vector2.ZERO
		_continue_btn.size = Vector2(btn_w, btn_h)
		_continue_btn.custom_minimum_size = Vector2(btn_w, btn_h)
		_continue_btn.visible = not intro_mode
		_style_continue_button(scale)
	if _continue_frame != null:
		_continue_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_continue_frame.visible = not intro_mode
	if _intro_title != null:
		_intro_title.visible = intro_mode
		if intro_mode:
			var title_h: float = 56.0 * scale
			var title_w: float = minf(view.x - 40.0 * scale, 520.0 * scale)
			_intro_title.add_theme_font_size_override("font_size", int(round(42.0 * scale)))
			_intro_title.size = Vector2(title_w, title_h)
			_intro_title.position = Vector2(view.x * 0.5 - title_w * 0.5, mid_y - title_h * 0.5)

	if intro_mode and _banner_global_rewards != null:
		_banner_global_rewards.visible = false
	elif _banner_global_rewards != null and _banner_global_rewards.visible:
		_banner_global_rewards.reset_size()
		var gw: float = maxf(_banner_global_rewards.get_combined_minimum_size().x, 80.0)
		var gh: float = maxf(_banner_global_rewards.get_combined_minimum_size().y, 24.0)
		_banner_global_rewards.size = Vector2(gw, gh)
		_banner_global_rewards.position = Vector2(view.x * 0.5 - gw * 0.5, mid_y + btn_h * 0.5 + 10.0 * scale)

	if _banner_combat_rewards != null:
		_banner_combat_rewards.visible = false

	if play_intro:
		_play_end_intro()


func _style_continue_button(scale: float) -> void:
	if _continue_btn == null:
		return
	var sc: float = maxf(0.5, scale)
	var pad: int = int(round(14.0 * sc))
	var radius: int = maxi(3, int(round(5.0 * sc)))
	var border: int = maxi(2, int(round(2.0 * sc)))
	var font_px: int = maxi(16, int(round(CONTINUE_BTN_FONT * sc)))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.06, 0.05, 0.04, 0.94)
	normal.border_color = COLOR_GOLD
	normal.set_border_width_all(border)
	normal.set_corner_radius_all(radius)
	normal.content_margin_left = pad
	normal.content_margin_right = pad
	normal.content_margin_top = pad
	normal.content_margin_bottom = pad
	normal.shadow_color = Color(0, 0, 0, 0.55)
	normal.shadow_size = maxi(4, int(round(8.0 * sc)))
	normal.shadow_offset = Vector2(0, 3.0 * sc)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.10, 0.06, 0.97)
	hover.border_color = Color(1.0, 0.92, 0.62, 1.0)
	hover.shadow_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.55)
	hover.shadow_size = maxi(8, int(round(14.0 * sc)))
	hover.shadow_offset = Vector2.ZERO

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.04, 0.03, 0.03, 0.98)
	pressed.border_color = Color(0.62, 0.50, 0.12, 1.0)
	pressed.content_margin_top = pad + maxi(1, int(round(2.0 * sc)))
	pressed.content_margin_bottom = maxi(2, pad - maxi(1, int(round(2.0 * sc))))
	pressed.shadow_size = maxi(2, int(round(4.0 * sc)))
	pressed.shadow_offset = Vector2(0, 1.0 * sc)

	_continue_btn.add_theme_stylebox_override("normal", normal)
	_continue_btn.add_theme_stylebox_override("hover", hover)
	_continue_btn.add_theme_stylebox_override("pressed", pressed)
	_continue_btn.add_theme_stylebox_override("focus", normal)
	_continue_btn.add_theme_color_override("font_color", COLOR_GOLD)
	_continue_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.70, 1.0))
	_continue_btn.add_theme_color_override("font_pressed_color", Color(0.62, 0.50, 0.14, 1.0))
	_continue_btn.add_theme_font_size_override("font_size", font_px)


func _style_skip_button() -> void:
	if _skip_btn == null:
		return
	var pad := 6
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.06, 0.05, 0.04, 0.94)
	normal.border_color = COLOR_GOLD
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(5)
	normal.content_margin_left = pad
	normal.content_margin_right = pad
	normal.content_margin_top = pad
	normal.content_margin_bottom = pad
	normal.shadow_color = Color(0, 0, 0, 0.55)
	normal.shadow_size = 6
	normal.shadow_offset = Vector2(0, 2)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.10, 0.06, 0.97)
	hover.border_color = Color(1.0, 0.92, 0.62, 1.0)
	hover.shadow_color = Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.55)
	hover.shadow_size = 10
	hover.shadow_offset = Vector2.ZERO

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.04, 0.03, 0.03, 0.98)
	pressed.border_color = Color(0.62, 0.50, 0.12, 1.0)
	pressed.content_margin_top = pad + 1
	pressed.content_margin_bottom = maxi(2, pad - 1)
	pressed.shadow_size = 3
	pressed.shadow_offset = Vector2(0, 1)

	_skip_btn.add_theme_stylebox_override("normal", normal)
	_skip_btn.add_theme_stylebox_override("hover", hover)
	_skip_btn.add_theme_stylebox_override("pressed", pressed)
	_skip_btn.add_theme_stylebox_override("focus", normal)
	_skip_btn.add_theme_color_override("font_color", COLOR_GOLD)
	_skip_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.70, 1.0))
	_skip_btn.add_theme_color_override("font_pressed_color", Color(0.62, 0.50, 0.14, 1.0))
	_skip_btn.add_theme_font_size_override("font_size", int(SKIP_BTN_FONT))


func _skip_button_should_show() -> bool:
	if not visible or not is_playing() or _finished:
		return false
	if _presentation_mode == "end":
		return false
	if str(get_banner_text()) != "":
		return false
	return true


func _resolve_skip_anchor_rect() -> Rect2:
	## Toujours relire CardDropZone : le rect se déplace au resize du viewport.
	var drop_zone: Control = _find_card_drop_zone()
	if drop_zone != null:
		_bind_skip_slot_watch(drop_zone)
		var live: Rect2 = drop_zone.get_global_rect()
		if live.size.x > 8.0 and live.size.y > 8.0:
			return live
	if _skip_anchor_rect.size.x > 8.0 and _skip_anchor_rect.size.y > 8.0:
		return _skip_anchor_rect
	return _fallback_skip_slot_rect()


func _fallback_skip_slot_rect() -> Rect2:
	## Repli sans HUD : slot 120×180 en bas à droite, au-dessus de Tour / Next Turn.
	var view: Vector2 = size
	if view.x < 2.0 or view.y < 2.0:
		view = Vector2(1280.0, 720.0)
	var zw: float = SKIP_SLOT_FALLBACK.x
	var zh: float = SKIP_SLOT_FALLBACK.y
	var x: float = view.x - 8.0 - zw
	var y: float = view.y - 8.0 - 52.0 - 6.0 - 24.0 - 6.0 - zh
	return Rect2(Vector2(x, y), Vector2(zw, zh))


func _find_card_drop_zone() -> Control:
	var search_root: Node = get_parent() if get_parent() != null else null
	if search_root == null:
		var tree: SceneTree = get_tree()
		if tree == null:
			tree = Engine.get_main_loop() as SceneTree
		if tree != null:
			search_root = tree.root
	if search_root == null:
		return null
	var named: Node = search_root.find_child("CardDropZone", true, false)
	return named as Control


func _bind_skip_viewport_watch() -> void:
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_skip_viewport_resized):
		vp.size_changed.connect(_on_skip_viewport_resized)


func _unbind_skip_viewport_watch() -> void:
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_skip_viewport_resized):
		vp.size_changed.disconnect(_on_skip_viewport_resized)


func _bind_skip_slot_watch(drop_zone: Control) -> void:
	if drop_zone == _skip_drop_zone:
		return
	_unbind_skip_slot_watch()
	_skip_drop_zone = drop_zone
	if _skip_drop_zone == null or not is_instance_valid(_skip_drop_zone):
		return
	if not _skip_drop_zone.item_rect_changed.is_connected(_on_skip_slot_rect_changed):
		_skip_drop_zone.item_rect_changed.connect(_on_skip_slot_rect_changed)
	if not _skip_drop_zone.resized.is_connected(_on_skip_slot_rect_changed):
		_skip_drop_zone.resized.connect(_on_skip_slot_rect_changed)


func _unbind_skip_slot_watch() -> void:
	if _skip_drop_zone != null and is_instance_valid(_skip_drop_zone):
		if _skip_drop_zone.item_rect_changed.is_connected(_on_skip_slot_rect_changed):
			_skip_drop_zone.item_rect_changed.disconnect(_on_skip_slot_rect_changed)
		if _skip_drop_zone.resized.is_connected(_on_skip_slot_rect_changed):
			_skip_drop_zone.resized.disconnect(_on_skip_slot_rect_changed)
	_skip_drop_zone = null


func _on_skip_viewport_resized() -> void:
	if _skip_button_should_show():
		_layout_skip_button()
		call_deferred("_layout_skip_button")


func _on_skip_slot_rect_changed() -> void:
	if _skip_button_should_show():
		_layout_skip_button()


func _layout_skip_button() -> void:
	if _skip_btn == null:
		return
	var zone_global: Rect2 = _resolve_skip_anchor_rect()
	var inv: Transform2D = get_global_transform().affine_inverse()
	var zone_local := Rect2(inv * zone_global.position, zone_global.size)
	if zone_local.size.x < 8.0 or zone_local.size.y < 8.0:
		zone_local = Rect2(_fallback_skip_slot_rect().position, SKIP_SLOT_FALLBACK)
	var inset: float = SKIP_SLOT_INSET
	var btn_w: float = minf(SKIP_BTN_W, maxf(48.0, zone_local.size.x - inset * 2.0))
	var btn_h: float = minf(SKIP_BTN_H, maxf(28.0, zone_local.size.y - inset * 2.0))
	_skip_btn.custom_minimum_size = Vector2(btn_w, btn_h)
	_skip_btn.size = Vector2(btn_w, btn_h)
	var pos := Vector2(
		zone_local.position.x + (zone_local.size.x - btn_w) * 0.5,
		zone_local.position.y + (zone_local.size.y - btn_h) * 0.5
	)
	var view: Vector2 = size
	if view.x < 2.0 or view.y < 2.0:
		view = get_viewport_rect().size
	pos.x = clampf(pos.x, 0.0, maxf(0.0, view.x - btn_w))
	pos.y = clampf(pos.y, 0.0, maxf(0.0, view.y - btn_h))
	_skip_btn.position = pos


func _sync_skip_button() -> void:
	if _skip_btn == null:
		return
	var show_btn: bool = _skip_button_should_show()
	_skip_btn.visible = show_btn
	_skip_btn.mouse_filter = Control.MOUSE_FILTER_STOP if show_btn else Control.MOUSE_FILTER_IGNORE
	if show_btn:
		_layout_skip_button()


func _on_skip_combat_pressed() -> void:
	if not _skip_button_should_show():
		return
	skip_to_end()


func _end_row_width(count: int, portrait_w: float, gap: float) -> float:
	if count <= 0:
		return 0.0
	return float(count) * portrait_w + float(count - 1) * gap


func _end_slot_height(scale: float) -> float:
	var h: float = END_PORTRAIT_H * scale + 4.0 * scale + END_HP_BAR_H * scale + 4.0 * scale
	h += END_STAMINA_BAR_H * scale
	return h


func _play_end_intro() -> void:
	_end_intro_played = true
	var scale: float = _end_ui_scale()
	var slide: float = END_INTRO_SLIDE * scale
	var dur: float = _dur(END_INTRO_SEC)
	if _banner_enemy_host != null:
		var enemy_final: Vector2 = _banner_enemy_host.position
		if dur <= 0.001:
			_banner_enemy_host.position = enemy_final
			_banner_enemy_host.modulate = Color(1, 1, 1, 1)
		else:
			_banner_enemy_host.position = enemy_final + Vector2(slide, 0.0)
			_banner_enemy_host.modulate = Color(1, 1, 1, 0)
			var tw_e := create_tween()
			_active_tweens.append(tw_e)
			tw_e.set_parallel(true)
			tw_e.tween_property(_banner_enemy_host, "position", enemy_final, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_e.tween_property(_banner_enemy_host, "modulate:a", 1.0, dur * 0.7)
	if _banner_ally_host != null:
		var ally_final: Vector2 = _banner_ally_host.position
		if dur <= 0.001:
			_banner_ally_host.position = ally_final
			_banner_ally_host.modulate = Color(1, 1, 1, 1)
		else:
			_banner_ally_host.position = ally_final + Vector2(-slide, 0.0)
			_banner_ally_host.modulate = Color(1, 1, 1, 0)
			var tw_a := create_tween()
			_active_tweens.append(tw_a)
			tw_a.set_parallel(true)
			tw_a.tween_property(_banner_ally_host, "position", ally_final, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_a.tween_property(_banner_ally_host, "modulate:a", 1.0, dur * 0.7)


func _end_frame_color(snap: Dictionary, is_ally: bool) -> Color:
	if not is_ally:
		if _end_enemy_is_unimportant(snap):
			return END_ENEMY_FRAME_MINOR
		return END_ENEMY_FRAME
	if _end_ally_is_temporary_affiliate(snap):
		return END_AFFILIATE_FRAME
	return _end_croyance_frame_color(_end_ally_croyance(snap))


func _end_croyance_frame_color(value: Variant) -> Color:
	## Même seuils / couleurs que CharacterDetailPanel.croyance_tier(_color).
	if value == null:
		return END_CROYANCE_NEUTRE
	var v: int = int(value)
	if v >= 80:
		return END_CROYANCE_HAUT
	if v >= 40:
		return END_CROYANCE_AMICAL
	if v >= 0:
		return END_CROYANCE_NEUTRE
	if v >= -40:
		return END_CROYANCE_BAS
	if v >= -80:
		return END_CROYANCE_TRES_BAS
	return END_CROYANCE_MENACE


func _end_ally_croyance(snap: Dictionary) -> Variant:
	if snap.has("croyance"):
		return snap.get("croyance")
	var hero: Variant = _end_hero_for_id(str(snap.get("id", "")))
	if hero == null:
		return null
	var gs: Node = _autoload_game_state()
	if gs != null and gs.has_method("effective_croyance"):
		return gs.call("effective_croyance", hero)
	if hero.get("croyance") != null:
		return hero.get("croyance")
	return null


func _end_ally_is_temporary_affiliate(snap: Dictionary) -> bool:
	## Helper : n'invente pas de règle ; lit uniquement un marquage déjà présent.
	for key in ["affilie", "affiliate", "temporary_affiliate", "affilie_temporaire"]:
		if snap.has(key) and bool(snap.get(key)):
			return true
	var hero: Variant = _end_hero_for_id(str(snap.get("id", "")))
	if hero == null:
		return false
	for key2 in ["affilie", "affiliate", "temporary_affiliate", "affilie_temporaire"]:
		var v: Variant = hero.get(key2)
		if v != null and bool(v):
			return true
	return false


func _is_ally_temporary_affiliate_id(id: String) -> bool:
	var hid: String = id.strip_edges()
	if hid == "":
		return false
	var snap: Dictionary = {"id": hid}
	if typeof(_result) == TYPE_DICTIONARY:
		for bucket in ["combatants", "initial_combatants"]:
			var arr: Variant = _result.get(bucket, [])
			if not (arr is Array):
				continue
			for snap_v in arr as Array:
				if typeof(snap_v) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = snap_v as Dictionary
				if str(d.get("id", "")) != hid:
					continue
				for key in ["affilie", "affiliate", "temporary_affiliate", "affilie_temporaire"]:
					if d.has(key):
						snap[key] = d.get(key)
	return _end_ally_is_temporary_affiliate(snap)


func _end_enemy_is_unimportant(snap: Dictionary) -> bool:
	## Helper : sans donnée d'importance, l'ennemi reste important (rouge).
	if snap.has("important"):
		return not bool(snap.get("important"))
	if snap.has("is_important"):
		return not bool(snap.get("is_important"))
	if snap.has("non_important"):
		return bool(snap.get("non_important"))
	return false


func _capture_end_initial_stamina() -> void:
	_end_initial_stamina.clear()
	for snap_v in _result.get("initial_combatants", []) as Array:
		if typeof(snap_v) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = snap_v as Dictionary
		var sid: String = str(snap.get("id", ""))
		if sid != "" and snap.has("stamina"):
			_end_initial_stamina[sid] = int(snap.get("stamina", 0))
	for snap_v2 in _result.get("combatants", []) as Array:
		if typeof(snap_v2) != TYPE_DICTIONARY:
			continue
		var snap2: Dictionary = snap_v2 as Dictionary
		var sid2: String = str(snap2.get("id", ""))
		if sid2 == "" or _end_initial_stamina.has(sid2):
			continue
		if snap2.has("stamina") and snap2.has("stamina_spent"):
			_end_initial_stamina[sid2] = int(snap2.get("stamina", 0)) + int(snap2.get("stamina_spent", 0))
	var gs: Node = _autoload_game_state()
	if gs == null:
		return
	for snap_v3 in _result.get("initial_combatants", []) as Array:
		if typeof(snap_v3) != TYPE_DICTIONARY:
			continue
		var snap3: Dictionary = snap_v3 as Dictionary
		var sid3: String = str(snap3.get("id", ""))
		if sid3 == "" or _end_initial_stamina.has(sid3):
			continue
		var hero: Variant = _end_hero_for_id(sid3)
		if hero != null and hero.get("stamina") != null:
			_end_initial_stamina[sid3] = int(hero.get("stamina"))


func _autoload_game_state() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameState")


func _end_hero_for_id(hero_id: String) -> Variant:
	var hid: String = hero_id.strip_edges()
	if hid == "":
		return null
	var gs: Node = _autoload_game_state()
	if gs == null:
		return null
	var groups: Variant = gs.get("player_groups")
	if groups is Array:
		for group_v in groups as Array:
			if group_v == null:
				continue
			var heroes_v: Variant = group_v.get("heroes")
			if not (heroes_v is Array):
				continue
			for hero_v in heroes_v as Array:
				if hero_v != null and str(hero_v.get("id")) == hid:
					return hero_v
	var player_hero: Variant = gs.get("player_hero")
	if player_hero != null and str(player_hero.get("id")) == hid:
		return player_hero
	return null


func _on_continue_pressed() -> void:
	if _skip_btn != null:
		_skip_btn.visible = false
	_clear_attack_vfx()
	_restore_ally_hp_bars()
	_restore_ally_bonus_badges()
	_combat_music_call("stop_combat_music_with_fade")
	closed.emit()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		_unbind_skip_slot_watch()
		_unbind_skip_viewport_watch()
		_clear_attack_vfx()
		_restore_ally_hp_bars()
		_restore_ally_bonus_badges()
		_combat_music_call("stop_combat_music_with_fade")


func _load_badge_textures() -> void:
	if _badge_ready_tex == null and ResourceLoader.exists(BADGE_BONUS_PATH):
		_badge_ready_tex = load(BADGE_BONUS_PATH) as Texture2D
	if _badge_used_tex == null and ResourceLoader.exists(BADGE_BONUS_USED_PATH):
		_badge_used_tex = load(BADGE_BONUS_USED_PATH) as Texture2D


func _find_anchor_bonus_triangle(anchor: Node) -> TextureRect:
	if anchor == null or not is_instance_valid(anchor):
		return null
	var via_prop: Variant = anchor.get("_bonus_triangle")
	if via_prop is TextureRect and is_instance_valid(via_prop):
		return via_prop as TextureRect
	var by_name: Node = anchor.get_node_or_null("BonusReadyTriangle")
	if by_name is TextureRect:
		return by_name as TextureRect
	return anchor.find_child("BonusReadyTriangle", true, false) as TextureRect


func _capture_ally_bonus_badges() -> void:
	_ally_bonus_backup.clear()
	_ally_bonus_restored = false
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot == null or slot.team != "ally":
			continue
		var anchor: Variant = ally_anchors.get(id)
		if not (anchor is Control):
			continue
		var tri: TextureRect = _find_anchor_bonus_triangle(anchor as Node)
		if tri == null:
			## Ancre sans badge (faux ancres de test) : pas de création.
			continue
		_ally_bonus_backup[id] = {
			"texture": tri.texture,
			"visible": tri.visible,
			"modulate": tri.modulate,
			"bonus_state": str(anchor.get("bonus_state")),
		}


func _restore_ally_bonus_badges() -> void:
	if _ally_bonus_restored:
		return
	_ally_bonus_restored = true
	for id in _ally_bonus_backup.keys():
		var anchor: Variant = ally_anchors.get(id)
		if not (anchor is Control):
			continue
		var tri: TextureRect = _find_anchor_bonus_triangle(anchor as Node)
		var bak: Dictionary = _ally_bonus_backup[id] as Dictionary
		if tri != null and is_instance_valid(tri):
			tri.texture = bak.get("texture") as Texture2D
			tri.visible = bool(bak.get("visible", false))
			tri.modulate = bak.get("modulate", Color.WHITE) as Color
		(anchor as Object).set("bonus_state", str(bak.get("bonus_state", "")))
		## État normal hors combat (signaux peuvent aussi rafraîchir).
		if (anchor as Object).has_method("refresh_bonus_triangle"):
			(anchor as Object).call("refresh_bonus_triangle")
	_ally_bonus_backup.clear()


func _reset_turn_badges_for_round() -> void:
	for id in _slots.keys():
		var slot: _CombatantSlot = _slots[id] as _CombatantSlot
		if slot == null:
			continue
		if slot.team == "ally" and _is_ally_temporary_affiliate_id(str(id)):
			_set_turn_badge_state(id, "hidden")
		elif slot.is_active_for_aggro():
			_set_turn_badge_state(id, "ready")
		else:
			_set_turn_badge_state(id, "hidden")


func _mark_turn_badge_played(id: String) -> void:
	if id == "" or not _slots.has(id):
		return
	var slot: _CombatantSlot = _slots[id] as _CombatantSlot
	if slot == null:
		return
	## Affilié temporaire : le triangle reste masqué, même après son action.
	if slot.team == "ally" and _is_ally_temporary_affiliate_id(id):
		_set_turn_badge_state(id, "hidden")
		return
	## Déjà hors combat (fuite / vaincu) : rester masqué.
	if not slot.is_active_for_aggro():
		_set_turn_badge_state(id, "hidden")
		return
	_set_turn_badge_state(id, "used")


func _set_turn_badge_state(id: String, state: String) -> void:
	_turn_badge_states[id] = state
	_apply_turn_badge_visual(id)


func _apply_turn_badge_visual(id: String) -> void:
	var state: String = str(_turn_badge_states.get(id, ""))
	var slot: _CombatantSlot = _slots.get(id) as _CombatantSlot
	if slot == null:
		return
	if slot.team == "enemy":
		slot.set_turn_badge(state, _badge_ready_tex, _badge_used_tex)
		return
	## Alliés : pilote le vrai triangle du PortraitSlot (si présent).
	var anchor: Variant = ally_anchors.get(id)
	if not (anchor is Control):
		return
	var tri: TextureRect = _find_anchor_bonus_triangle(anchor as Node)
	if tri == null:
		return
	if _is_ally_temporary_affiliate_id(id):
		_turn_badge_states[id] = "hidden"
		tri.visible = false
		(anchor as Object).set("bonus_state", "")
		if (anchor as Object).has_method("_position_bonus_triangle"):
			(anchor as Object).call("_position_bonus_triangle")
		return
	match state:
		"ready":
			tri.visible = true
			if _badge_ready_tex != null:
				tri.texture = _badge_ready_tex
			(anchor as Object).set("bonus_state", "ready")
		"used":
			tri.visible = true
			if _badge_used_tex != null:
				tri.texture = _badge_used_tex
			elif _badge_ready_tex != null:
				tri.texture = _badge_ready_tex
			(anchor as Object).set("bonus_state", "used")
		_:
			tri.visible = false
			(anchor as Object).set("bonus_state", "")
	if (anchor as Object).has_method("_position_bonus_triangle"):
		(anchor as Object).call("_position_bonus_triangle")


func _kill_tweens() -> void:
	for tw in _active_tweens:
		if tw is Tween and is_instance_valid(tw):
			(tw as Tween).kill()
	_active_tweens.clear()
	_kill_hp_tweens()
	_hide_aggro_bars()
	_clear_attack_vfx()


func _wait(sec: float) -> void:
	if sec <= 0.0 or _cancel_auto:
		await get_tree().process_frame
		return
	await get_tree().create_timer(sec).timeout


func _slot_state(id: String, expected_team: String) -> Dictionary:
	var slot: _CombatantSlot = _slots.get(id) as _CombatantSlot
	if slot == null or slot.team != expected_team:
		return {}
	var rect: Rect2 = Rect2()
	if slot.team == "ally":
		rect = _ally_rect_local(id)
	elif slot._frame != null:
		rect = Rect2(slot._frame.position, slot._frame.size)
	return {
		"id": slot.combatant_id,
		"name": slot.display_name,
		"hp": slot.hp,
		"max_hp": slot.max_hp,
		"shield": slot.shield_max,
		"shield_available": slot.shield_available,
		"stunned": slot.stunned,
		"fled": slot.fled,
		"defeated": slot.defeated,
		"portrait_path": slot.portrait_path,
		"has_texture": slot.has_texture,
		"fallback": slot.using_fallback,
		"hp_text": slot.get_hp_text(),
		"has_portrait_image": slot.team == "enemy" and slot.has_texture,
		"rect": rect,
		"classe": str(_id_to_classe.get(id, "")),
		"flee_logo_visible": slot.is_flee_logo_visible(),
		"death_logo_visible": slot.is_death_logo_visible(),
	}

