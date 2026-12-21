extends RefCounted

## Formatage croyance / stats / jauges et payloads de survol de la fiche héros.
## Aucune référence à character_detail_panel.gd.

const GuardianBonusesLib := preload("res://scripts/stats/guardian_bonuses.gd")
const StatDescriptions := preload("res://scripts/ui/stat_descriptions.gd")
const StatBreakdownLib := preload("res://scripts/ui/stat_breakdown.gd")

## Constantes visuelles (dupliquées ; character_detail_panel.gd conserve les siennes).
const GAUGE_TIER_LABEL_W := 108.0
const COLOR_MUTED := Color(0.604, 0.584, 0.549, 1) ## #9a958c
const COLOR_MENACE_FILL := Color(0.047, 0.055, 0.071, 1) ## #0c0e12 pastille Menace

## Seuils croyance (valeur ≥) → tier id
const CROYANCE_THRESHOLDS: Array[Dictionary] = [
	{"min": 80, "tier": "haut", "label": "High", "color": Color(0.788, 0.635, 0.153, 1)}, ## #c9a227
	{"min": 40, "tier": "amical", "label": "Friendly", "color": Color(0.361, 0.729, 0.494, 1)}, ## #5cba7e
	{"min": 0, "tier": "neutre", "label": "Neutral", "color": Color(0.29, 0.557, 0.769, 1)}, ## #4a8ec4
	{"min": -40, "tier": "bas", "label": "Low", "color": Color(0.878, 0.478, 0.165, 1)}, ## #e07a2a
	{"min": -80, "tier": "tres_bas", "label": "Very low", "color": Color(0.816, 0.314, 0.235, 1)}, ## #d0503c
]


static func croyance_tier(value: Variant) -> String:
	if value == null:
		return "neutre"
	var v: int = int(value)
	for entry in CROYANCE_THRESHOLDS:
		if v >= int(entry["min"]):
			return str(entry["tier"])
	return "menace"


static func croyance_tier_label(tier: String) -> String:
	match tier:
		"haut":
			return "High"
		"amical":
			return "Friendly"
		"neutre":
			return "Neutral"
		"bas":
			return "Low"
		"tres_bas":
			return "Very low"
		"menace":
			return "Threat"
		_:
			return "Neutral"


static func croyance_tier_color(tier: String) -> Color:
	for entry in CROYANCE_THRESHOLDS:
		if str(entry["tier"]) == tier:
			return entry["color"] as Color
	if tier == "menace":
		return COLOR_MENACE_FILL
	return Color(0.29, 0.557, 0.769, 1) ## Neutre fallback #4a8ec4


static func croyance_fill_ratio(value: int) -> float:
	## Même formule web relationGaugePct : −100 → 0, 0 → 0.5, +100 → 1 (clamp).
	var v: int = clampi(value, -100, 100)
	return clampf((float(v) + 100.0) / 200.0, 0.0, 1.0)


static func format_nourriture_display(effective: Variant) -> String:
	## Taux net/h : négatif avec signe, positif avec +, zéro sans signe.
	if effective == null:
		return "—"
	if typeof(effective) != TYPE_INT and typeof(effective) != TYPE_FLOAT:
		return "—"
	var e: int = int(round(float(effective)))
	if e > 0:
		return "+%d" % e
	return str(e)


static func format_stat_display(_base: Variant, effective: Variant, _is_primary: bool) -> String:
	## Affiche uniquement la valeur réelle (effective). Base et modificateurs restent
	## dans le détail au survol (stat_breakdown). Signature inchangée pour les appels.
	if effective == null:
		return "—"
	if typeof(effective) != TYPE_INT and typeof(effective) != TYPE_FLOAT:
		return "—"
	return str(int(round(float(effective))))


static func axis_of_gauge(row: Control) -> Control:
	if row == null:
		return null
	return row.get_node_or_null("AxisSlider") as Control


static func axis_hover_payload(axis: Control) -> Dictionary:
	if axis == null or not is_instance_valid(axis) or not axis.has_method("hover_value_text"):
		return {}
	var text: String = str(axis.call("hover_value_text")).strip_edges()
	if text == "":
		return {}
	var payload: Dictionary = {"title": text, "body": "", "compact": true}
	if axis.has_meta("hover_title_color"):
		var c: Variant = axis.get_meta("hover_title_color")
		if typeof(c) == TYPE_COLOR and (c as Color).a > 0.0:
			payload["title_color"] = c
	return payload


static func item_hover_payload(hero: Variant, slot_index: int) -> Dictionary:
	if hero == null or not hero.has_item_in_slot(slot_index):
		return {}
	var value: Variant = hero.item_slots[slot_index]
	if typeof(value) == TYPE_DICTIONARY:
		var d: Dictionary = value as Dictionary
		var title: String = str(d.get("name", ""))
		var gid: String = GuardianBonusesLib.gid_from_item_id(str(d.get("id", "")))
		if gid != "":
			## Même convention vert/rouge que la carte gardien (bonus_parts).
			var parts: Array = GuardianBonusesLib.bonus_parts(gid)
			var lines: Array = []
			for part in parts:
				var amount: int = int((part as Dictionary).get("amount", 0))
				var kind: String = "positive" if amount >= 0 else "negative"
				lines.append(
					{
						"type": "term",
						"amount_text": str((part as Dictionary).get("text", "")),
						"source": "",
						"kind": kind,
					}
				)
			if not lines.is_empty():
				return {"title": title, "stat": {"lines": lines, "description": ""}}
		var body: String = str(d.get("effect_text", ""))
		## [Consommable] reste ; [Objet] n'est plus préfixé sur la popup d'objet.
		if str(d.get("lifetime", "persistent")) == "turn":
			body = CardData.with_item_type_prefix(
				body,
				CardData.item_type_prefix_for_slot_item(d.get("lifetime", "persistent"))
			)
		return {
			"title": title,
			"body": body,
		}
	return {"title": str(value), "body": ""}


static func stat_hover_payload(hero: Variant, key: String, label_text: String) -> Dictionary:
	var desc: String = StatDescriptions.for_key(key)
	if hero == null or hero.stats.is_empty() or not hero.stats.has(key):
		return {
			"title": label_text,
			"body": "%s\n%s" % ["—", desc],
		}
	var bd: Dictionary = StatBreakdownLib.for_hero(hero, key)
	if bool(bd.get("missing", false)):
		return {
			"title": label_text,
			"body": "%s\n%s" % ["—", desc],
		}
	var lines: Array = bd.get("lines", []) as Array
	return {
		"title": label_text,
		"stat": {
			"lines": lines,
			"description": desc,
		},
	}


static func set_gauge_row(
	row: Control,
	label_text: String,
	value: Variant,
	fill_color: Color,
	show_gauge: bool,
	label_color: Color = Color(0, 0, 0, 0)
) -> void:
	## label_color transparent (a=0) = hériter de fill_color. Color() GDScript = noir opaque :
	## ne jamais l'utiliser comme sentinelle (bug noms Relations invisibles).
	var tier_lbl: Label = row.get_node_or_null("TierLabel") as Label
	var axis: Control = row.get_node_or_null("AxisSlider") as Control
	var tier_color: Color = fill_color if show_gauge else COLOR_MUTED
	if label_color.a > 0.0:
		tier_color = label_color
	if tier_lbl != null:
		tier_lbl.text = label_text
		tier_lbl.custom_minimum_size = Vector2(GAUGE_TIER_LABEL_W, 0)
		tier_lbl.add_theme_color_override("font_color", tier_color)
	if axis != null and axis.has_method("configure"):
		axis.call("configure", value, fill_color if show_gauge else COLOR_MUTED, show_gauge)
		axis.set_meta("hover_title_color", tier_color)
