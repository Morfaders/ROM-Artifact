extends RefCounted


## Construit un aperçu de drag dont la racine et tous les enfants ignorent la souris.
static func make(
	preview_size: Vector2,
	fill_color: Color,
	texture: Texture2D = null,
	fallback_text: String = "",
	label_font_size: int = -1
) -> PanelContainer:
	var preview := PanelContainer.new()
	preview.custom_minimum_size = preview_size
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_fill := ColorRect.new()
	preview_fill.color = fill_color
	preview_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.add_child(preview_fill)
	if texture != null:
		var preview_img := TextureRect.new()
		preview_img.texture = texture
		preview_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		preview_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		preview.add_child(preview_img)
	elif not fallback_text.is_empty():
		var preview_label := Label.new()
		preview_label.text = fallback_text
		preview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		preview_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if label_font_size > 0:
			preview_label.add_theme_font_size_override("font_size", label_font_size)
		preview.add_child(preview_label)
	_force_ignore_recursive(preview)
	return preview


static func _force_ignore_recursive(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control:
			_force_ignore_recursive(child as Control)
