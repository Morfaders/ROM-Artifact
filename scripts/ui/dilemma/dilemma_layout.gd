extends RefCounted

## Géométrie et layout du dilemme (720p / HD, éventail, inspection).
## Aucune référence à dilemma_overlay.gd.

## Constantes de layout (dupliquées ; dilemma_overlay.gd conserve les siennes).
const BASE_CARD_W := 260.0
const MIN_CARD_W_HD := 260.0
const MIN_CARD_W_720 := 248.0
const HOVER_LIFT := 22.0
const FAN_ROT_MIN := -10.0
const FAN_ROT_MAX := 10.0
const ARC_LIFT := 16.0
const OVERLAP_RATIO := 0.38
const SMALL_FAN_MAX := 3
const SMALL_FAN_GAP := 16.0
const TITLE_TOP_HD := 100.0
const TITLE_TOP_720 := 80.0
const PORTRAIT_RESERVE_HD := 132.0
const PORTRAIT_RESERVE_720 := 120.0


static func viewport_size(host: Control) -> Vector2:
	var vp: Vector2 = Vector2.ZERO
	if host != null and host.get_viewport() != null:
		vp = host.get_viewport().get_visible_rect().size
	if host != null and (vp.x <= 1.0 or vp.y <= 1.0) and host.size.x > 1.0 and host.size.y > 1.0:
		vp = host.size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1280, 720)
	return vp


static func min_card_w(vp: Vector2) -> float:
	if vp.x >= 1920.0 and vp.y >= 1080.0:
		return MIN_CARD_W_HD
	return MIN_CARD_W_720


static func title_top(vp: Vector2) -> float:
	if vp.y >= 1080.0 or vp.x >= 1920.0:
		return TITLE_TOP_HD
	return TITLE_TOP_720


static func portrait_reserve(vp: Vector2) -> float:
	if vp.y >= 1080.0:
		return PORTRAIT_RESERVE_HD
	return PORTRAIT_RESERVE_720


static func aabb_size(card_w: float, card_h: float, rot_deg: float) -> Vector2:
	var rad: float = deg_to_rad(rot_deg)
	var c: float = absf(cos(rad))
	var s: float = absf(sin(rad))
	return Vector2(card_w * c + card_h * s, card_h * c + card_w * s)


static func fan_step(count: int, card_w: float, card_h: float) -> float:
	if count <= 1:
		return 0.0
	if count <= SMALL_FAN_MAX:
		var aabb: Vector2 = aabb_size(card_w, card_h, absf(FAN_ROT_MAX))
		return aabb.x + SMALL_FAN_GAP
	return card_w * (1.0 - OVERLAP_RATIO)


static func compute_card_size(vp: Vector2, displayed_count: int) -> Vector2:
	var count: int = maxi(displayed_count, 1)
	var top: float = title_top(vp)
	var title_block: float = top + 42.0 + 24.0 + 12.0
	var pad_x: float = 36.0
	var avail_w: float = maxf(120.0, vp.x - pad_x * 2.0)
	var avail_h: float = maxf(160.0, vp.y - title_block - portrait_reserve(vp))
	var aabb_factor: float = aabb_size(1.0, 1.5, absf(FAN_ROT_MAX)).x
	var span_units: float = 1.0
	var gap_px: float = 0.0
	if count <= SMALL_FAN_MAX:
		span_units = aabb_factor * float(count)
		gap_px = SMALL_FAN_GAP * float(maxi(0, count - 1))
	else:
		var step_ratio: float = 1.0 - OVERLAP_RATIO
		span_units = 1.0 + step_ratio * float(maxi(0, count - 1)) + 0.18
	var max_w_h: float = (avail_h - HOVER_LIFT - ARC_LIFT) / 1.5
	var max_w_w: float = (avail_w - gap_px) / maxf(span_units, 1.0)
	var fit_w: float = minf(max_w_h, max_w_w)
	var min_w: float = min_card_w(vp)
	var w: float = minf(BASE_CARD_W, fit_w)
	if fit_w >= min_w:
		w = maxf(w, min_w)
	return Vector2(w, w * 1.5)


static func layout_fan(
	vp: Vector2,
	title_label: Label,
	subtitle_label: Label,
	fan_host: Control,
	card_slots: Array[Control],
	card_w: float,
	card_h: float,
	hovered_index: int,
	inspecting: bool
) -> void:
	if title_label == null or fan_host == null:
		return
	var title_h: float = 42.0
	var sub_h: float = 24.0
	var top: float = title_top(vp)
	title_label.position = Vector2(0, top)
	title_label.size = Vector2(vp.x, title_h)
	subtitle_label.position = Vector2(0, top + title_h)
	subtitle_label.size = Vector2(vp.x, sub_h)

	var host_top: float = top + title_h + sub_h + 12.0
	var host_bottom: float = vp.y - portrait_reserve(vp)
	fan_host.position = Vector2(0, host_top)
	fan_host.size = Vector2(vp.x, maxf(80.0, host_bottom - host_top))

	var count: int = card_slots.size()
	if count <= 0:
		return
	var step: float = fan_step(count, card_w, card_h)
	var span: float = card_w + step * float(maxi(0, count - 1))
	var center_x: float = vp.x * 0.5
	var fan_h: float = maxf(80.0, host_bottom - host_top)
	var center_y: float = host_top + fan_h * 0.50
	var aabb_h: float = aabb_size(card_w, card_h, absf(FAN_ROT_MAX)).y
	var min_cy: float = host_top + aabb_h * 0.5
	var max_cy: float = host_bottom - aabb_h * 0.5
	if max_cy >= min_cy:
		center_y = clampf(center_y, min_cy, max_cy)
	var start_x: float = center_x - span * 0.5
	var host_origin: Vector2 = fan_host.position

	for i in range(count):
		var node: Control = card_slots[i]
		if not is_instance_valid(node):
			continue
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1)
		var rot: float = lerpf(FAN_ROT_MIN, FAN_ROT_MAX, t)
		var arc: float = -ARC_LIFT * (1.0 - absf(t - 0.5) * 2.0)
		var x: float = start_x + step * float(i)
		var y: float = center_y - card_h * 0.5 + arc
		node.size = Vector2(card_w, card_h)
		node.custom_minimum_size = Vector2(card_w, card_h)
		node.pivot_offset = Vector2(card_w * 0.5, card_h * 0.5)
		node.set_meta("rest_rot", rot)
		node.set_meta("rest_z", i)
		node.set_meta("base_local", Vector2(x - host_origin.x, y - host_origin.y))
		var hovered: bool = i == hovered_index and not inspecting
		if hovered:
			node.position = (node.get_meta("base_local") as Vector2) + Vector2(0, -HOVER_LIFT)
			node.rotation_degrees = 0.0
			node.z_index = 20
		else:
			node.position = node.get_meta("base_local") as Vector2
			node.rotation_degrees = rot
			node.z_index = i
		var face: Control = node.get_node_or_null("CardFace") as Control
		if face != null:
			face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func rest_pose_for_index(
	idx: int,
	card_slots: Array[Control],
	fan_host: Control,
	fallback_rect: Rect2,
	fallback_rot: float
) -> Dictionary:
	var out := {"rect": fallback_rect, "rot": fallback_rot}
	if idx < 0 or idx >= card_slots.size() or fan_host == null:
		return out
	var slot: Control = card_slots[idx]
	if slot == null or not is_instance_valid(slot):
		return out
	var base_local: Vector2 = slot.get_meta("base_local", slot.position) as Vector2
	var rest_rot: float = float(slot.get_meta("rest_rot", slot.rotation_degrees))
	out["rect"] = Rect2(fan_host.position + base_local, slot.size)
	out["rot"] = rest_rot
	return out
