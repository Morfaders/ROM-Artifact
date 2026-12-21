extends "res://scripts/location_screen.gd"

## Docks : même structure que l'Église + info héros / thème musical.

const DOCKS_CHROME_GAP := 4.0
const DOCKS_CHROME_WIDTH := 420.0

@onready var info_label: Label = %InfoLabel
@onready var theme_option: OptionButton = %ThemeOption
@onready var theme_label: Label = $ThemeLabel


func _ready() -> void:
	super._ready()
	_refresh_info()
	theme_option.clear()
	theme_option.add_item("Smugglers' Dock", 0)
	theme_option.add_item("Thieves' Harp", 1)
	theme_option.select(GameState.docks_theme)
	theme_option.item_selected.connect(_on_theme_selected)
	if info_label != null:
		info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if theme_label != null:
		theme_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	call_deferred("_layout_docks_chrome")


func _layout_chrome() -> void:
	super._layout_chrome()
	_layout_docks_chrome()


func _layout_docks_chrome() -> void:
	if title_label == null or size.x <= 0.0:
		return
	var screen_cx: float = get_viewport_rect().size.x * 0.5
	var parent_cx: float = global_position.x + size.x * 0.5
	var delta_x: float = screen_cx - parent_cx
	var half_w: float = DOCKS_CHROME_WIDTH * 0.5
	var y: float = title_label.offset_bottom + DOCKS_CHROME_GAP

	if info_label != null:
		var info_h: float = info_label.get_combined_minimum_size().y
		if info_h <= 0.0:
			info_h = 20.0
		info_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		info_label.offset_left = -half_w + delta_x
		info_label.offset_right = half_w + delta_x
		info_label.offset_top = y
		info_label.offset_bottom = y + info_h
		y = info_label.offset_bottom + DOCKS_CHROME_GAP

	if theme_label != null:
		var th: float = theme_label.get_combined_minimum_size().y
		if th <= 0.0:
			th = 18.0
		theme_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		theme_label.offset_left = -half_w + delta_x
		theme_label.offset_right = half_w + delta_x
		theme_label.offset_top = y
		theme_label.offset_bottom = y + th
		y = theme_label.offset_bottom + DOCKS_CHROME_GAP

	if theme_option != null:
		var opt_size: Vector2 = theme_option.get_combined_minimum_size()
		var opt_w: float = maxf(220.0, opt_size.x)
		var opt_h: float = opt_size.y
		if opt_h <= 0.0:
			opt_h = 28.0
		theme_option.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		theme_option.offset_left = -opt_w * 0.5 + delta_x
		theme_option.offset_right = opt_w * 0.5 + delta_x
		theme_option.offset_top = y
		theme_option.offset_bottom = y + opt_h


func _refresh_info() -> void:
	var hero: GameState.Hero = GameState.player_hero
	if hero == null:
		info_label.text = ""
		return
	var region_name: String = GameState.get_region_name(hero.coordinate.region_id)
	info_label.text = "%s : region %s, (%d, %d)" % [
		hero.name,
		region_name,
		hero.coordinate.x,
		hero.coordinate.y,
	]


func _on_theme_selected(index: int) -> void:
	MusicManager.set_docks_theme(index)
