extends RefCounted

const STACK_GAP := 4.0
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")


static func portrait_metrics(host: Control) -> Dictionary:
	var row: HBoxContainer = host.get_node_or_null("%PortraitRow") as HBoxContainer
	var manage: Control = host.get_node_or_null("%GroupManageButton") as Control
	var slot_rects: Array[Rect2] = []
	var slot_size := Vector2(96, 96)
	var separation := 8
	var row_top := host.size.y
	if row != null:
		separation = row.get_theme_constant("separation")
		row_top = row.get_global_rect().position.y
		for i in range(mini(row.get_child_count(), GameState.MAX_HEROES_PER_GROUP)):
			var slot: Control = row.get_child(i) as Control
			if slot == null:
				continue
			var rect: Rect2 = slot.get_global_rect()
			slot_rects.append(rect)
			if i == 0:
				slot_size = rect.size
	var manage_rect := Rect2()
	if manage != null:
		manage_rect = manage.get_global_rect()
	return {
		"slot_rects": slot_rects,
		"slot_size": slot_size,
		"separation": separation,
		"row_top": row_top,
		"manage_rect": manage_rect,
	}


static func compute_panel_rect(
	host: Control,
	hero_list: Control,
	close_button: Control,
	metrics: Dictionary
) -> Dictionary:
	var slot_rects: Array = metrics["slot_rects"]
	var manage_rect: Rect2 = metrics["manage_rect"]
	var row_top: float = float(metrics["row_top"])
	if slot_rects.is_empty():
		return {}
	var first: Rect2 = slot_rects[0]
	var last: Rect2 = slot_rects[slot_rects.size() - 1]
	hero_list.reset_size()
	var list_h: float = hero_list.get_combined_minimum_size().y
	var max_stack_top: float = 8.0
	var close_h: float = close_button.custom_minimum_size.y
	var available: float = row_top - STACK_GAP - max_stack_top - close_h
	var scroll_h: float = minf(list_h, maxf(0.0, available))
	var content_h: float = close_h + scroll_h
	var panel_left: float = minf(manage_rect.position.x, first.position.x) - host.global_position.x
	## Élargit à droite pour l'encart nourriture de chaque rangée, sans sortir de l'écran.
	var food_extra: float = GroupFoodDisplay.PANEL_EXTRA_WIDTH
	var panel_right: float = last.position.x + last.size.x - host.global_position.x + food_extra
	var max_right: float = host.size.x - 4.0
	if panel_right > max_right:
		panel_right = max_right
	var panel_bottom: float = row_top - STACK_GAP - host.global_position.y
	var panel_top: float = panel_bottom - content_h
	if panel_top < max_stack_top:
		panel_top = max_stack_top
		content_h = panel_bottom - panel_top
		scroll_h = maxf(0.0, content_h - close_h)
	var panel_rect := Rect2(
		panel_left,
		panel_top,
		maxf(40.0, panel_right - panel_left),
		maxf(40.0, content_h)
	)
	var row_width: float = last.position.x + last.size.x - first.position.x
	var scroll_pos := Vector2(first.position.x - host.global_position.x - panel_left, close_h)
	## Scroll = portraits + encart ; borné à la largeur utile du panneau.
	var scroll_width: float = minf(row_width + food_extra, maxf(row_width, panel_rect.size.x - scroll_pos.x))
	var scroll_size := Vector2(scroll_width, scroll_h)
	var close_pos := Vector2(manage_rect.position.x - host.global_position.x - panel_left, 0.0)
	var rail_x: float = (
		manage_rect.position.x + manage_rect.size.x * 0.5 - 1.0 - host.global_position.x - panel_left
	)
	var rail_top: float = close_pos.y + close_h
	var rail_rect := Rect2(rail_x, rail_top, 2.0, maxf(0.0, content_h - rail_top))
	return {
		"panel_rect": panel_rect,
		"scroll_pos": scroll_pos,
		"scroll_size": scroll_size,
		"close_pos": close_pos,
		"rail_rect": rail_rect,
	}
