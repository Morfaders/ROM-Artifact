extends VBoxContainer

const SLOT_PATH := "res://scripts/ui/drawer_hero_slot.gd"
const PortraitCrop := preload("res://scripts/ui/portrait_crop.gd")
const GroupFoodDisplay := preload("res://scripts/ui/group_food_display.gd")


func setup(
	group_index: int,
	slot_size: Vector2 = Vector2.ZERO,
	separation: int = 8,
	header_only: bool = false
) -> void:
	if slot_size.x < 1.0 or slot_size.y < 1.0:
		slot_size = PortraitCrop.slot_size()
	if header_only:
		name = "ActiveGroupBanner"
		set_meta("drawer_active_banner", group_index)
	else:
		set_meta("drawer_group_row", group_index)
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 4)
	var group: GameState.PlayerGroup = GameState.player_groups[group_index] as GameState.PlayerGroup
	# Bannière active : même look que les autres rangées (pas de marqueur ● / teinte).
	var is_active: bool = (not header_only) and group_index == GameState.active_group_index
	var header := HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_theme_constant_override("separation", 6)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var name_edit := LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.placeholder_text = "Group name"
	name_edit.text = group.name
	if is_active:
		name_edit.modulate = Color(1.0, 0.92, 0.72, 1.0)
	var captured: int = group_index
	name_edit.text_submitted.connect(func(new_text: String) -> void:
		_validate_rename(captured, name_edit, new_text)
	)
	name_edit.focus_exited.connect(func() -> void:
		_validate_rename(captured, name_edit, name_edit.text)
	)
	header.add_child(name_edit)

	if is_active:
		var marker := Label.new()
		marker.text = "●"
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(marker)

	if group.heroes.is_empty():
		var remove_btn := Button.new()
		remove_btn.text = "−"
		remove_btn.focus_mode = Control.FOCUS_NONE
		remove_btn.custom_minimum_size = Vector2(28, 28)
		remove_btn.flat = true
		remove_btn.tooltip_text = "Delete empty group"
		var remove_index: int = group_index
		remove_btn.pressed.connect(func() -> void: GameState.delete_empty_group(remove_index))
		header.add_child(remove_btn)
	add_child(header)

	if header_only:
		return

	var slots := HBoxContainer.new()
	slots.name = "SlotsRow"
	slots.mouse_filter = Control.MOUSE_FILTER_PASS
	slots.add_theme_constant_override("separation", separation)
	var slot_script: GDScript = load(SLOT_PATH) as GDScript
	for slot_i in range(GameState.MAX_HEROES_PER_GROUP):
		var hero: GameState.Hero = null
		if slot_i < group.heroes.size():
			hero = group.heroes[slot_i] as GameState.Hero
		var slot: PanelContainer = slot_script.new() as PanelContainer
		slot.call("setup", group_index, slot_i, hero, slot_size)
		slots.add_child(slot)
	## Encart nourriture à droite des 5 portraits (pas sur la bannière header_only).
	var food_box: VBoxContainer = GroupFoodDisplay.ensure_food_box(slots, "GroupFoodBox")
	GroupFoodDisplay.update_food_box(food_box, group)
	add_child(slots)


func update_name_text(group_name: String) -> void:
	var edit: LineEdit = get_node_or_null("Header/NameEdit") as LineEdit
	if edit == null or edit.has_focus():
		return
	if edit.text != group_name:
		edit.text = group_name


func refresh_slot_visuals() -> void:
	if not has_meta("drawer_group_row"):
		return
	var group_index: int = int(get_meta("drawer_group_row"))
	if group_index < 0 or group_index >= GameState.player_groups.size():
		return
	var group: GameState.PlayerGroup = GameState.player_groups[group_index] as GameState.PlayerGroup
	var box: HBoxContainer = get_node_or_null("SlotsRow") as HBoxContainer
	if box == null:
		return
	for slot_i in range(mini(box.get_child_count(), GameState.MAX_HEROES_PER_GROUP)):
		var slot: PanelContainer = box.get_child(slot_i) as PanelContainer
		if slot == null or not slot.has_method("setup"):
			continue
		var hero: GameState.Hero = null
		if slot_i < group.heroes.size():
			hero = group.heroes[slot_i] as GameState.Hero
		var slot_size: Vector2 = slot.custom_minimum_size
		if slot_size.x < 1.0 or slot_size.y < 1.0:
			slot_size = PortraitCrop.slot_size()
		slot.call("setup", group_index, slot_i, hero, slot_size)
	refresh_food_display()


func refresh_food_display() -> void:
	if not has_meta("drawer_group_row"):
		return
	var group_index: int = int(get_meta("drawer_group_row"))
	if group_index < 0 or group_index >= GameState.player_groups.size():
		return
	var group: GameState.PlayerGroup = GameState.player_groups[group_index] as GameState.PlayerGroup
	var slots: HBoxContainer = get_node_or_null("SlotsRow") as HBoxContainer
	if slots == null:
		return
	var food_box: VBoxContainer = GroupFoodDisplay.ensure_food_box(slots, "GroupFoodBox")
	GroupFoodDisplay.update_food_box(food_box, group)


func _validate_rename(group_index: int, edit: LineEdit, new_text: String) -> void:
	if group_index < 0 or group_index >= GameState.player_groups.size():
		return
	var group: GameState.PlayerGroup = GameState.player_groups[group_index] as GameState.PlayerGroup
	var cleaned: String = new_text.strip_edges()
	if cleaned.is_empty():
		edit.text = group.name
		return
	if cleaned == group.name:
		return
	GameState.rename_group(group_index, cleaned)
