extends PanelContainer
class_name HoverDetailPopup

## Fenêtre de détail au survol (items, passifs, stats) — une instance réutilisée.

const COLOR_BG := Color(0.07, 0.07, 0.08, 0.96)
const COLOR_GOLD := Color(0.788, 0.635, 0.153, 1) ## #c9a227
const COLOR_TEXT := Color(0.925, 0.91, 0.875, 1) ## #ece8df
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1) ## #9a958c
const COLOR_POSITIVE := Color(0.361, 0.878, 0.459, 1) ## #5CE075
const COLOR_NEGATIVE := Color(0.941, 0.376, 0.376, 1) ## #F06060
const COLOR_SEP := Color(0.788, 0.635, 0.153, 0.35)

const TITLE_FONT_SIZE := 16
const BODY_FONT_SIZE := 13
const TOTAL_FONT_SIZE := 15
const BODY_MAX_WIDTH := 260.0
const GAP_PX := 8.0
const AMOUNT_COL_MIN_WIDTH := 48.0
const RULE_WIDTH := 56.0
const META_ATTACHED := "hover_detail_attached"
const COMPACT_PAD_H := 11.0
const COMPACT_PAD_V := 5.0
const COMPACT_MOUSE_GAP := 12.0
const COMPACT_BORDER := 1
const NORMAL_PAD := 10
const NORMAL_BORDER := 2

var _title_label: Label
var _body_label: Label
var _inner_col: VBoxContainer
var _panel_style: StyleBoxFlat
var _stat_block: VBoxContainer
var _stat_total: Label
var _stat_sep_top: ColorRect
var _stat_grid: VBoxContainer
var _stat_sep_bottom: ColorRect
var _stat_description: Label
var _target: Control = null
var _target_exit_cb: Callable = Callable()
var _compact_mode: bool = false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _title_label != null:
		return
	name = "HoverDetailPopup"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 100

	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = COLOR_BG
	_panel_style.set_border_width_all(NORMAL_BORDER)
	_panel_style.border_color = COLOR_GOLD
	_panel_style.set_corner_radius_all(4)
	_panel_style.set_content_margin_all(NORMAL_PAD)
	add_theme_stylebox_override("panel", _panel_style)

	_inner_col = VBoxContainer.new()
	_inner_col.name = "HoverDetailInner"
	_inner_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner_col.add_theme_constant_override("separation", 6)
	add_child(_inner_col)

	_title_label = Label.new()
	_title_label.name = "HoverDetailTitle"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_color_override("font_color", COLOR_GOLD)
	_title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_inner_col.add_child(_title_label)

	_body_label = Label.new()
	_body_label.name = "HoverDetailBody"
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.add_theme_color_override("font_color", COLOR_TEXT)
	_body_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_inner_col.add_child(_body_label)

	_stat_block = VBoxContainer.new()
	_stat_block.name = "StatBlock"
	_stat_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat_block.visible = false
	_stat_block.add_theme_constant_override("separation", 6)
	_stat_block.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_inner_col.add_child(_stat_block)

	## Conservés pour compat find_child, toujours masqués (total en bas du calcul).
	_stat_total = Label.new()
	_stat_total.name = "StatTotal"
	_stat_total.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat_total.visible = false
	_stat_block.add_child(_stat_total)

	_stat_sep_top = _make_separator("StatSepTop")
	_stat_sep_top.visible = false
	_stat_block.add_child(_stat_sep_top)

	_stat_grid = VBoxContainer.new()
	_stat_grid.name = "StatBreakdownGrid"
	_stat_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat_grid.add_theme_constant_override("separation", 2)
	_stat_block.add_child(_stat_grid)

	_stat_sep_bottom = _make_separator("StatSepBottom")
	_stat_block.add_child(_stat_sep_bottom)

	_stat_description = Label.new()
	_stat_description.name = "StatDescription"
	_stat_description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat_description.add_theme_color_override("font_color", COLOR_TEXT)
	_stat_description.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	_stat_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stat_description.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_stat_block.add_child(_stat_description)

	_force_ignore_mouse(self)


func _make_separator(sep_name: String) -> ColorRect:
	var sep := ColorRect.new()
	sep.name = sep_name
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sep.color = COLOR_SEP
	sep.custom_minimum_size = Vector2(0, 1)
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sep


func _force_ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_force_ignore_mouse(child)


func _set_simple_mode() -> void:
	_ensure_built()
	_stat_block.visible = false
	_clear_stat_rows()


func _set_stat_mode() -> void:
	_ensure_built()
	_body_label.visible = false
	_body_label.text = ""
	_stat_block.visible = true
	_stat_total.visible = false
	_stat_total.text = ""
	_stat_sep_top.visible = false


func _clear_stat_rows() -> void:
	if _stat_grid == null:
		return
	for child in _stat_grid.get_children():
		_stat_grid.remove_child(child)
		child.queue_free()


func _color_for_kind(kind: String) -> Color:
	match kind:
		"positive":
			return COLOR_POSITIVE
		"negative":
			return COLOR_NEGATIVE
		_:
			return COLOR_TEXT


func _add_amount_source_row(
	row_name: String, amount_text: String, source: String, kind: String, font_size: int
) -> void:
	var row := HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)

	var amount := Label.new()
	amount.name = "StatAmount"
	amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amount.text = amount_text
	amount.custom_minimum_size = Vector2(AMOUNT_COL_MIN_WIDTH, 0)
	amount.add_theme_color_override("font_color", _color_for_kind(kind))
	amount.add_theme_font_size_override("font_size", font_size)
	row.add_child(amount)

	var source_lbl := Label.new()
	source_lbl.name = "StatSource"
	source_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	source_lbl.text = source
	source_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	source_lbl.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	source_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(source_lbl)

	_stat_grid.add_child(row)


func _add_stat_rule(rule_name: String) -> void:
	var row := HBoxContainer.new()
	row.name = rule_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)

	var bar := ColorRect.new()
	bar.name = "StatRuleBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.color = COLOR_SEP
	bar.custom_minimum_size = Vector2(RULE_WIDTH, 1)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)

	_stat_grid.add_child(row)


func _enter_compact_mode() -> void:
	_ensure_built()
	_compact_mode = true
	if _panel_style != null:
		_panel_style.set_border_width_all(COMPACT_BORDER)
		_panel_style.content_margin_left = COMPACT_PAD_H
		_panel_style.content_margin_right = COMPACT_PAD_H
		_panel_style.content_margin_top = COMPACT_PAD_V
		_panel_style.content_margin_bottom = COMPACT_PAD_V
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.custom_minimum_size = Vector2.ZERO
	_body_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_body_label.custom_minimum_size = Vector2.ZERO
	_body_label.visible = false
	_body_label.text = ""
	_stat_block.custom_minimum_size = Vector2.ZERO
	_stat_description.custom_minimum_size = Vector2.ZERO
	if _inner_col != null:
		_inner_col.custom_minimum_size = Vector2.ZERO
		_inner_col.add_theme_constant_override("separation", 0)
	custom_minimum_size = Vector2.ZERO


func _restore_normal_layout() -> void:
	_ensure_built()
	set_process(false)
	_compact_mode = false
	if _panel_style != null:
		_panel_style.set_border_width_all(NORMAL_BORDER)
		_panel_style.set_content_margin_all(NORMAL_PAD)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title_label.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_stat_block.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	_stat_description.custom_minimum_size = Vector2(BODY_MAX_WIDTH, 0)
	if _inner_col != null:
		_inner_col.custom_minimum_size = Vector2.ZERO
		_inner_col.add_theme_constant_override("separation", 6)
	custom_minimum_size = Vector2.ZERO


## Petite boîte chiffre (sliders) : opt-in via payload compact.
## title_color sentinelle Color(0,0,0,0) → or par défaut.
func show_compact_for(target: Control, text: String, title_color: Color = Color(0, 0, 0, 0)) -> void:
	_ensure_built()
	_unbind_target()
	_enter_compact_mode()
	_target = target
	_title_label.text = text
	if title_color.a > 0.0:
		_title_label.add_theme_color_override("font_color", title_color)
	else:
		_title_label.add_theme_color_override("font_color", COLOR_GOLD)
	_set_simple_mode()
	_body_label.text = ""
	_body_label.visible = false
	visible = true
	reset_size()
	if target != null and is_instance_valid(target):
		_target_exit_cb = _on_target_tree_exiting
		if not target.tree_exiting.is_connected(_target_exit_cb):
			target.tree_exiting.connect(_target_exit_cb)
	_force_ignore_mouse(self)
	set_process(true)
	call_deferred("_reposition_compact")


## lines : Array de {type, amount_text?, source?, kind?} —
## type in "term"|"rule"|"subtotal"|"multiplier"|"total".
## Compat : si `lines` vide et `rows` fourni via overload, voir show_stat_for_legacy.
func show_stat_for(
	target: Control, title: String, lines: Array, description: String
) -> void:
	_ensure_built()
	_restore_normal_layout()
	_unbind_target()
	_target = target
	_title_label.text = title
	_title_label.add_theme_color_override("font_color", COLOR_GOLD)
	_set_stat_mode()
	_stat_sep_bottom.visible = true
	_clear_stat_rows()

	var mod_index := 0
	var term_index := 0
	var rule_index := 0
	var subtotal_index := 0
	var mult_index := 0

	for i in range(lines.size()):
		var row_data: Variant = lines[i]
		if typeof(row_data) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row_data as Dictionary
		var line_type: String = str(d.get("type", "term"))
		match line_type:
			"rule":
				_add_stat_rule("StatRule_%d" % rule_index)
				rule_index += 1
			"subtotal":
				_add_amount_source_row(
					"StatSubtotal_%d" % subtotal_index,
					str(d.get("amount_text", "")),
					str(d.get("source", "")),
					str(d.get("kind", "base")),
					BODY_FONT_SIZE
				)
				subtotal_index += 1
			"multiplier":
				_add_amount_source_row(
					"StatMultiplier_%d" % mult_index,
					str(d.get("amount_text", "")),
					str(d.get("source", "")),
					str(d.get("kind", "base")),
					BODY_FONT_SIZE
				)
				mult_index += 1
			"total":
				_add_amount_source_row(
					"StatFinalTotal",
					str(d.get("amount_text", "")),
					str(d.get("source", "")),
					str(d.get("kind", "base")),
					TOTAL_FONT_SIZE
				)
			_:
				## term
				var kind: String = str(d.get("kind", "base"))
				var row_name: String
				if kind == "base":
					## Première ligne « base » nommée StatTerm_base ; autres termes neutres indexés.
					if term_index == 0 and str(d.get("source", "")) == "(base)":
						row_name = "StatTerm_base"
					else:
						row_name = "StatTerm_%d" % term_index
					term_index += 1
				else:
					row_name = "StatTerm_mod_%d" % mod_index
					mod_index += 1
					term_index += 1
				_add_amount_source_row(
					row_name,
					str(d.get("amount_text", "")),
					str(d.get("source", "")),
					kind,
					BODY_FONT_SIZE
				)

	var desc: String = description.strip_edges()
	_stat_description.text = desc
	_stat_description.visible = desc != ""
	visible = true
	reset_size()
	if target != null and is_instance_valid(target):
		_target_exit_cb = _on_target_tree_exiting
		if not target.tree_exiting.is_connected(_target_exit_cb):
			target.tree_exiting.connect(_target_exit_cb)
	_force_ignore_mouse(self)
	call_deferred("_reposition")


## Compat anciens appels (total_text + rows) → construit lines puis délègue.
func show_stat_for_legacy(
	target: Control, title: String, total_text: String, rows: Array, description: String
) -> void:
	var lines: Array = []
	for row_data in rows:
		if typeof(row_data) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = row_data as Dictionary
		lines.append(
			{
				"type": "term",
				"amount_text": str(d.get("amount_text", "")),
				"source": str(d.get("source", "")),
				"kind": str(d.get("kind", "base")),
			}
		)
	lines.append({"type": "rule"})
	lines.append({"type": "total", "amount_text": total_text, "source": "", "kind": "base"})
	show_stat_for(target, title, lines, description)


func show_for(target: Control, title: String, body: String) -> void:
	_ensure_built()
	_restore_normal_layout()
	_unbind_target()
	_target = target
	_title_label.text = title
	_title_label.add_theme_color_override("font_color", COLOR_GOLD)
	_set_simple_mode()
	_body_label.text = body
	_body_label.visible = body.strip_edges() != ""
	visible = true
	reset_size()
	if target != null and is_instance_valid(target):
		_target_exit_cb = _on_target_tree_exiting
		if not target.tree_exiting.is_connected(_target_exit_cb):
			target.tree_exiting.connect(_target_exit_cb)
	call_deferred("_reposition")


func hide_popup() -> void:
	_unbind_target()
	_target = null
	visible = false
	_restore_normal_layout()


func is_showing_for(target: Control) -> bool:
	return visible and _target != null and is_instance_valid(_target) and _target == target


static func attach(control: Control, popup: PanelContainer, provider: Callable) -> void:
	if control == null or popup == null or not provider.is_valid():
		return
	if not popup.has_method("show_for") or not popup.has_method("hide_popup"):
		return
	if control.get_meta(META_ATTACHED, false):
		return
	control.set_meta(META_ATTACHED, true)
	control.mouse_entered.connect(
		func() -> void:
			if not is_instance_valid(popup) or not is_instance_valid(control):
				return
			var info: Variant = provider.call()
			if typeof(info) != TYPE_DICTIONARY:
				return
			var d: Dictionary = info as Dictionary
			var title: String = str(d.get("title", "")).strip_edges()
			if d.has("stat") and popup.has_method("show_stat_for"):
				var stat_raw: Variant = d.get("stat", {})
				if typeof(stat_raw) != TYPE_DICTIONARY:
					return
				var stat: Dictionary = stat_raw as Dictionary
				var description: String = str(stat.get("description", ""))
				var lines: Array = stat.get("lines", []) as Array
				if lines.is_empty() and (stat.has("rows") or stat.has("total_text")):
					## Compat ancien payload rows + total_text.
					if popup.has_method("show_stat_for_legacy"):
						popup.call(
							"show_stat_for_legacy",
							control,
							title,
							str(stat.get("total_text", "")),
							stat.get("rows", []) as Array,
							description
						)
						return
				if title == "" and lines.is_empty() and description.strip_edges() == "":
					return
				popup.call("show_stat_for", control, title, lines, description)
				return
			var body: String = str(d.get("body", "")).strip_edges()
			if title == "" and body == "":
				return
			## Mode compact (sliders) : petite boîte au-dessus de la souris.
			if bool(d.get("compact", false)) and popup.has_method("show_compact_for"):
				var compact_tc := Color(0, 0, 0, 0)
				if d.has("title_color") and typeof(d.get("title_color")) == TYPE_COLOR:
					compact_tc = d.get("title_color") as Color
				popup.call("show_compact_for", control, title, compact_tc)
				return
			popup.call("show_for", control, title, body)
			## Teinte optionnelle du titre (ex. palier jauge) sans changer show_for.
			if d.has("title_color") and typeof(d.get("title_color")) == TYPE_COLOR:
				var tc: Color = d.get("title_color") as Color
				if tc.a > 0.0:
					var title_lbl: Label = popup.get_node_or_null("HoverDetailInner/HoverDetailTitle") as Label
					if title_lbl == null:
						title_lbl = popup.find_child("HoverDetailTitle", true, false) as Label
					if title_lbl != null:
						title_lbl.add_theme_color_override("font_color", tc)
	)
	control.mouse_exited.connect(
		func() -> void:
			if (
				is_instance_valid(popup)
				and popup.has_method("is_showing_for")
				and bool(popup.call("is_showing_for", control))
			):
				popup.call("hide_popup")
	)


func _on_target_tree_exiting() -> void:
	hide_popup()


func _unbind_target() -> void:
	if _target != null and is_instance_valid(_target) and _target_exit_cb.is_valid():
		if _target.tree_exiting.is_connected(_target_exit_cb):
			_target.tree_exiting.disconnect(_target_exit_cb)
	_target_exit_cb = Callable()


func _process(_delta: float) -> void:
	if _compact_mode and visible:
		_reposition_compact()
	else:
		set_process(false)


func _compact_anchor_point() -> Vector2:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var near_origin: bool = mouse.length() < 0.5
	if _target != null and is_instance_valid(_target):
		var tr: Rect2 = _target.get_global_rect()
		if near_origin or not tr.has_point(mouse):
			return tr.get_center()
	return mouse


func _reposition_compact() -> void:
	if not visible or not _compact_mode:
		return
	_ensure_built()
	reset_size()
	var popup_size: Vector2 = size
	if popup_size.x < 1.0 or popup_size.y < 1.0:
		popup_size = get_combined_minimum_size()
	var vp: Rect2 = get_viewport().get_visible_rect()
	var anchor: Vector2 = _compact_anchor_point()
	var pos := Vector2(anchor.x - popup_size.x * 0.5, anchor.y - COMPACT_MOUSE_GAP - popup_size.y)
	## Trop près du haut → sous le curseur.
	if pos.y < vp.position.y:
		pos.y = anchor.y + COMPACT_MOUSE_GAP
	pos.x = clampf(pos.x, vp.position.x, maxf(vp.position.x, vp.position.x + vp.size.x - popup_size.x))
	pos.y = clampf(pos.y, vp.position.y, maxf(vp.position.y, vp.position.y + vp.size.y - popup_size.y))
	global_position = pos


func _reposition() -> void:
	if not visible:
		return
	if _compact_mode:
		_reposition_compact()
		return
	_ensure_built()
	reset_size()
	var popup_size: Vector2 = get_combined_minimum_size()
	if size.x > popup_size.x:
		popup_size.x = size.x
	if size.y > popup_size.y:
		popup_size.y = size.y
	var vp: Rect2 = get_viewport().get_visible_rect()
	var pos := Vector2.ZERO
	if _target != null and is_instance_valid(_target):
		var tr: Rect2 = _target.get_global_rect()
		## Préférence : à droite de l'élément.
		pos = Vector2(tr.position.x + tr.size.x + GAP_PX, tr.position.y)
		if pos.x + popup_size.x > vp.position.x + vp.size.x:
			## Sinon à gauche.
			pos.x = tr.position.x - GAP_PX - popup_size.x
		if pos.y + popup_size.y > vp.position.y + vp.size.y:
			## Sinon au-dessus du bas de l'élément.
			pos.y = tr.position.y + tr.size.y - popup_size.y
		if pos.y < vp.position.y:
			## Ou juste sous l'élément.
			pos.y = tr.position.y + tr.size.y + GAP_PX
	else:
		pos = vp.position + Vector2(GAP_PX, GAP_PX)
	pos.x = clampf(pos.x, vp.position.x, maxf(vp.position.x, vp.position.x + vp.size.x - popup_size.x))
	pos.y = clampf(pos.y, vp.position.y, maxf(vp.position.y, vp.position.y + vp.size.y - popup_size.y))
	global_position = pos
	## Seconde passe après layout (taille réelle connue).
	if not has_meta("_reposition_pass2"):
		set_meta("_reposition_pass2", true)
		call_deferred("_reposition_finalize")


func _reposition_finalize() -> void:
	remove_meta("_reposition_pass2")
	if not visible:
		return
	if _compact_mode:
		_reposition_compact()
		return
	reset_size()
	var popup_size: Vector2 = size
	if popup_size.x < 1.0 or popup_size.y < 1.0:
		popup_size = get_combined_minimum_size()
	var vp: Rect2 = get_viewport().get_visible_rect()
	var pos: Vector2 = global_position
	pos.x = clampf(pos.x, vp.position.x, maxf(vp.position.x, vp.position.x + vp.size.x - popup_size.x))
	pos.y = clampf(pos.y, vp.position.y, maxf(vp.position.y, vp.position.y + vp.size.y - popup_size.y))
	global_position = pos
