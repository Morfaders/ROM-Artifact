extends SceneTree

const GARAMOND_PATH := "res://assets/fonts/eb-garamond-latin-500-normal.woff2"
const START_MENU_TITLE_FONT_PATHS: Array[String] = [
	"res://assets/fonts/cinzel-latin-700-normal.woff2",
	"res://assets/fonts/Cinzel.ttf",
]

const TEXT_TYPES: Array[String] = [
	"Label",
	"Button",
	"CheckButton",
	"OptionButton",
	"RichTextLabel",
	"LinkButton",
	"MenuButton",
	"LineEdit",
	"TextEdit",
	"PopupMenu",
]

var _failed: int = 0
var _passed: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_project_theme()
	_check_scene("res://scenes/start_menu.tscn")
	await _check_main_with_groups()
	_check_scene("res://scenes/ui/portrait_slot.tscn")
	_check_scene("res://scenes/church.tscn")
	_check_scene("res://scenes/stairway.tscn")
	_check_scene("res://scenes/water_chamber.tscn")
	_check_docks_with_popup()
	print("")
	print("RESULT: %d PASS, %d FAIL" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _ok(label: String) -> void:
	_passed += 1
	print("PASS: %s" % label)


func _fail(label: String) -> void:
	_failed += 1
	print("FAIL: %s" % label)


func _resolve_font_path(font: Font) -> String:
	if font == null:
		return ""
	if font is FontVariation:
		return _resolve_font_path((font as FontVariation).base_font)
	var path: String = font.resource_path
	if path.is_empty() and font is FontFile:
		path = (font as FontFile).resource_path
	return path


func _is_text_control(node: Node) -> bool:
	for type_name in TEXT_TYPES:
		if node.get_class() == type_name:
			return true
	return false


func _get_theme_font(node: Node) -> Font:
	if node is Control:
		return (node as Control).get_theme_font("font")
	if node is Window:
		return (node as Window).get_theme_font("font")
	return null


func _is_start_menu_title(node: Node, context: String) -> bool:
	return context == "start_menu.tscn" and node.name == "Title" and node.get_class() == "Label"


func _check_node_font(node: Node, context: String) -> void:
	var font: Font = _get_theme_font(node)
	var path: String = _resolve_font_path(font)
	var label: String = "%s/%s (%s) -> %s" % [context, node.name, node.get_class(), path]
	if _is_start_menu_title(node, context):
		if path in START_MENU_TITLE_FONT_PATHS:
			_ok(label)
		else:
			_fail("%s (attendu Cinzel)" % label)
		return
	if path == GARAMOND_PATH:
		_ok(label)
	else:
		_fail(label)


func _walk_text_nodes(node: Node, context: String) -> void:
	if _is_text_control(node):
		_check_node_font(node, context)
	for child in node.get_children():
		_walk_text_nodes(child, context)


func _check_project_theme() -> void:
	var theme: Theme = load("res://assets/fonts/ui_theme.tres") as Theme
	if theme == null:
		_fail("load ui_theme.tres")
		return
	var path: String = _resolve_font_path(theme.default_font)
	if path == GARAMOND_PATH:
		_ok("project theme default_font -> %s" % path)
	else:
		_fail("project theme default_font -> %s" % path)


func _instantiate(path: String) -> Node:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		_fail("load %s" % path)
		return null
	var instance: Node = packed.instantiate()
	if instance == null:
		_fail("instantiate %s" % path)
		return null
	root.add_child(instance)
	return instance


func _check_scene(path: String) -> void:
	var instance: Node = _instantiate(path)
	if instance == null:
		return
	_walk_text_nodes(instance, path.get_file())
	instance.queue_free()


func _check_main_with_groups() -> void:
	var gs: Node = root.get_node_or_null("/root/GameState")
	if gs == null:
		_fail("GameState autoload")
		return
	while gs.player_groups.size() < 2:
		gs.add_group()
	var instance: Node = _instantiate("res://scenes/main.tscn")
	if instance == null:
		return
	await process_frame
	await process_frame
	# Ouvrir le tiroir pour inclure CreateRow / PlusLabel dans le parcours polices.
	var drawer: Control = instance.get_node_or_null("%GroupDrawer") as Control
	if drawer != null and drawer.has_method("open_drawer"):
		drawer.call("open_drawer", false)
		await process_frame
		await process_frame
	_walk_text_nodes(instance, "main.tscn")
	var plus: Label = null
	if drawer != null:
		var hero_list: Node = drawer.get_node_or_null("%DrawerHeroList")
		if hero_list != null:
			for child in hero_list.get_children():
				if child.has_meta("drawer_create_row") or child.name == "CreateRow":
					plus = child.get_node_or_null("PlusLabel") as Label
					if plus == null:
						plus = child.find_child("PlusLabel", true, false) as Label
					break
	if plus != null:
		var plus_path: String = _resolve_font_path(plus.get_theme_font("font"))
		if plus_path == GARAMOND_PATH:
			_ok("main.tscn CreateRow/PlusLabel -> %s" % GARAMOND_PATH)
		else:
			_fail("main.tscn CreateRow/PlusLabel -> %s (got '%s')" % [GARAMOND_PATH, plus_path])
	else:
		_fail("main.tscn CreateRow/PlusLabel exists")
	var group_column: Node = instance.get_node_or_null("%GroupColumn")
	if group_column == null:
		_fail("main.tscn/%GroupColumn exists")
	else:
		var dynamic_count: int = 0
		for child in group_column.get_children():
			if child is Button:
				dynamic_count += 1
		if dynamic_count >= 2:
			_ok("main.tscn dynamic group buttons count >= 2 (got %d)" % dynamic_count)
		else:
			_fail("main.tscn dynamic group buttons count >= 2 (got %d)" % dynamic_count)

	## Hover détail fiche personnage : polices + tailles minimales.
	var detail: Control = instance.get_node_or_null("%CharacterDetailPanel") as Control
	if detail == null:
		_fail("main.tscn HoverDetailPopup (fiche absente)")
	else:
		var hero: Variant = null
		if gs.player_groups.size() > 0:
			var group: Variant = gs.player_groups[0]
			if group != null and group.heroes.size() > 0:
				hero = group.heroes[0]
		if hero == null:
			_fail("main.tscn HoverDetailPopup (pas de héros)")
		else:
			detail.call("open_hero", hero)
			await process_frame
			await process_frame
			var title: Label = detail.find_child("HoverDetailTitle", true, false) as Label
			var body: Label = detail.find_child("HoverDetailBody", true, false) as Label
			var force_row: Control = detail.find_child("Stat_force", true, false) as Control
			if title == null or body == null:
				_fail("main.tscn HoverDetailTitle/Body exist")
			else:
				_check_node_font(title, "main.tscn HoverDetail")
				_check_node_font(body, "main.tscn HoverDetail")
				var title_sz: int = title.get_theme_font_size("font_size")
				var body_sz: int = body.get_theme_font_size("font_size")
				if title_sz >= 14:
					_ok("HoverDetailTitle font_size >= 14 (got %d)" % title_sz)
				else:
					_fail("HoverDetailTitle font_size >= 14 (got %d)" % title_sz)
				if body_sz >= 12:
					_ok("HoverDetailBody font_size >= 12 (got %d)" % body_sz)
				else:
					_fail("HoverDetailBody font_size >= 12 (got %d)" % body_sz)
				## Mode stat : StatFinalTotal / StatDescription / StatAmount aussi ≥ 12.
				if force_row != null:
					force_row.mouse_entered.emit()
					await process_frame
					await process_frame
					var final_row: Control = detail.find_child("StatFinalTotal", true, false) as Control
					var stat_final: Label = (
						final_row.find_child("StatAmount", true, false) as Label if final_row else null
					)
					var stat_desc: Label = detail.find_child("StatDescription", true, false) as Label
					var base_row: Control = detail.find_child("StatTerm_base", true, false) as Control
					var stat_amount: Label = (
						base_row.find_child("StatAmount", true, false) as Label if base_row else null
					)
					for pair in [
						[stat_final, "StatFinalTotal"],
						[stat_desc, "StatDescription"],
						[stat_amount, "StatAmount"],
					]:
						var lbl: Label = pair[0] as Label
						var lbl_name: String = str(pair[1])
						if lbl == null:
							_fail("main.tscn %s exist (mode stat)" % lbl_name)
							continue
						_check_node_font(lbl, "main.tscn HoverDetail %s" % lbl_name)
						var sz: int = lbl.get_theme_font_size("font_size")
						if sz >= 12:
							_ok("%s font_size >= 12 (got %d)" % [lbl_name, sz])
						else:
							_fail("%s font_size >= 12 (got %d)" % [lbl_name, sz])
					force_row.mouse_exited.emit()
					await process_frame
			detail.call("close_panel")
	instance.queue_free()


func _check_docks_with_popup() -> void:
	var instance: Node = _instantiate("res://scenes/docks.tscn")
	if instance == null:
		return
	_walk_text_nodes(instance, "docks.tscn")
	var theme_option: OptionButton = instance.get_node_or_null("%ThemeOption") as OptionButton
	if theme_option == null:
		_fail("docks.tscn/%ThemeOption exists")
	else:
		var popup: PopupMenu = theme_option.get_popup()
		if popup == null:
			_fail("docks.tscn ThemeOption PopupMenu exists")
		else:
			_check_node_font(popup, "docks.tscn")
	instance.queue_free()
