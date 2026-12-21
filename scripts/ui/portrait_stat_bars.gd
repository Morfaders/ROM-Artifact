extends RefCounted

## Fabrique les barres vie / stamina (affichage seul).
const CombatEndEnergyBarScript := preload("res://scripts/ui/combat_end_energy_bar.gd")

const HP_BAR_HEIGHT := 7
const STAMINA_BAR_HEIGHT := 4
const BAR_SEP := 0
## Alias conservé pour appels existants (hauteur vie).
const BAR_HEIGHT := HP_BAR_HEIGHT

const HP_FILL := Color(0.28, 0.78, 0.32, 1)
const HP_BG := Color(0.28, 0.1, 0.1, 1)
const STAMINA_FILL := Color(0.92, 0.82, 0.18, 1)
const STAMINA_BG := Color(0.16, 0.14, 0.06, 1)

const ENERGY_BAR_NAME := "EnergyBar"
const META_TINT := "energy_tint"
const META_BASELINE := "combat_baseline"
const META_CONNECTED := "energy_bar_connected"


static func make_bar(fill_color: Color, bg_color: Color, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.custom_minimum_size = Vector2(0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.clip_contents = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.set_content_margin_all(0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	ensure_energy_bar(bar, fill_color)
	return bar


static func make_hp_bar() -> ProgressBar:
	return make_bar(HP_FILL, HP_BG, HP_BAR_HEIGHT)


static func make_stamina_bar() -> ProgressBar:
	return make_bar(STAMINA_FILL, STAMINA_BG, STAMINA_BAR_HEIGHT)


static func apply_hero(hp_bar: ProgressBar, stamina_bar: ProgressBar, hero: GameState.Hero) -> void:
	if hp_bar == null or stamina_bar == null:
		return
	if hero == null:
		hp_bar.visible = false
		stamina_bar.visible = false
		hp_bar.value = 0.0
		stamina_bar.value = 0.0
		ensure_energy_bar(hp_bar, _tint_for_bar(hp_bar, HP_FILL))
		ensure_energy_bar(stamina_bar, _tint_for_bar(stamina_bar, STAMINA_FILL))
		_set_energy_bar_visible(hp_bar, false)
		_set_energy_bar_visible(stamina_bar, false)
		return
	hp_bar.visible = true
	stamina_bar.visible = true
	hp_bar.value = ratio(hero.hp, hero.max_hp)
	stamina_bar.value = ratio(hero.stamina, hero.max_stamina)
	ensure_energy_bar(hp_bar, _tint_for_bar(hp_bar, HP_FILL))
	ensure_energy_bar(stamina_bar, _tint_for_bar(stamina_bar, STAMINA_FILL))
	_set_energy_bar_visible(hp_bar, true)
	_set_energy_bar_visible(stamina_bar, true)


static func ratio(current: float, maximum: float) -> float:
	if maximum <= 0.0:
		return 0.0
	return clampf(float(current) / float(maximum), 0.0, 1.0)


static func ensure_energy_bar(bar: ProgressBar, tint: Color) -> Control:
	if bar == null:
		return null
	bar.clip_contents = false
	bar.set_meta(META_TINT, tint)
	var energy: Control = bar.get_node_or_null(ENERGY_BAR_NAME) as Control
	if energy == null:
		energy = CombatEndEnergyBarScript.new() as Control
		energy.name = ENERGY_BAR_NAME
		energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		energy.clip_contents = false
		_fit_energy_bar(bar, energy)
		bar.add_child(energy)
	else:
		energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		energy.clip_contents = false
		_fit_energy_bar(bar, energy)
	if not bool(bar.get_meta(META_CONNECTED, false)):
		bar.set_meta(META_CONNECTED, true)
		bar.value_changed.connect(_on_energy_value_changed.bind(bar))
		bar.visibility_changed.connect(_on_energy_visibility_changed.bind(bar))
		bar.resized.connect(_on_energy_bar_resized.bind(bar))
	sync_energy_bar(bar)
	_set_energy_bar_visible(bar, bar.visible)
	return energy


static func sync_energy_bar(bar: ProgressBar) -> void:
	if bar == null or not is_instance_valid(bar):
		return
	var energy: Control = bar.get_node_or_null(ENERGY_BAR_NAME) as Control
	if energy == null:
		return
	var remain_ratio: float = _bar_ratio(bar)
	var initial_ratio: float = remain_ratio
	if bar.has_meta(META_BASELINE):
		var baseline: float = float(bar.get_meta(META_BASELINE))
		initial_ratio = maxf(baseline, remain_ratio)
	var tint: Color = _tint_for_bar(bar, HP_FILL)
	if energy.has_method("configure"):
		energy.call("configure", remain_ratio, initial_ratio, 1.0, tint)
	_fit_energy_bar(bar, energy)
	_set_energy_bar_visible(bar, bar.visible)


static func set_combat_baseline(bar: ProgressBar, initial_ratio: float) -> void:
	if bar == null:
		return
	ensure_energy_bar(bar, _tint_for_bar(bar, HP_FILL))
	bar.set_meta(META_BASELINE, clampf(initial_ratio, 0.0, 1.0))
	sync_energy_bar(bar)


static func clear_combat_baseline(bar: ProgressBar) -> void:
	if bar == null:
		return
	if bar.has_meta(META_BASELINE):
		bar.remove_meta(META_BASELINE)
	sync_energy_bar(bar)


static func _bar_ratio(bar: ProgressBar) -> float:
	var span: float = bar.max_value - bar.min_value
	if span <= 0.0:
		return 0.0
	return clampf((bar.value - bar.min_value) / span, 0.0, 1.0)


static func _tint_for_bar(bar: ProgressBar, fallback: Color) -> Color:
	if bar != null and bar.has_meta(META_TINT):
		var stored: Variant = bar.get_meta(META_TINT)
		if typeof(stored) == TYPE_COLOR:
			return stored as Color
	if bar != null:
		var fill: StyleBox = bar.get_theme_stylebox("fill")
		if fill is StyleBoxFlat:
			var c: Color = (fill as StyleBoxFlat).bg_color
			return Color(c.r, c.g, c.b, 1.0)
	return fallback


static func _fit_energy_bar(bar: ProgressBar, energy: Control) -> void:
	if bar == null or energy == null:
		return
	energy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func _set_energy_bar_visible(bar: ProgressBar, should_show: bool) -> void:
	if bar == null:
		return
	var energy: Control = bar.get_node_or_null(ENERGY_BAR_NAME) as Control
	if energy == null:
		return
	energy.visible = should_show and bar.visible
	var sparks: CPUParticles2D = energy.get_node_or_null("BarSparks") as CPUParticles2D
	if sparks != null and not energy.visible:
		sparks.emitting = false


static func _on_energy_value_changed(_value: float, bar: ProgressBar) -> void:
	sync_energy_bar(bar)


static func _on_energy_visibility_changed(bar: ProgressBar) -> void:
	sync_energy_bar(bar)


static func _on_energy_bar_resized(bar: ProgressBar) -> void:
	if bar == null or not is_instance_valid(bar):
		return
	var energy: Control = bar.get_node_or_null(ENERGY_BAR_NAME) as Control
	if energy == null:
		return
	_fit_energy_bar(bar, energy)
	sync_energy_bar(bar)
