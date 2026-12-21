extends RefCounted

## Crop carré centré sur la tête (AtlasTexture à l'exécution, originaux intacts).

const CASE_SIZE := 96.0
const DEFAULT_SIDE := 300.0
const DEFAULT_ORIGIN := Vector2(50, 0)

## Régions exactes (Rect2) mesurées à l'outil de cadrage — priorité sur REGION_ORIGINS.
const REGION_RECTS: Dictionary = {
	"pretre_vampire.png": Rect2(0, 84, 400, 400),
	"doublure.png": Rect2(0, 10, 338, 338),
	"prince.png": Rect2(44, 19, 315, 315),
}

## Coin haut-gauche (x, y) pour un carré de côté 300, mesuré sur les images réelles.
const REGION_ORIGINS: Dictionary = {
	"magicien.png": Vector2(40, 20),
	"contrebandier.png": Vector2(55, 0),
	"marchand.png": Vector2(55, 0),
	"pretre.png": Vector2(65, 40),
	"mdps.webp": Vector2(70, 0),
	"support.webp": Vector2(60, 0),
	"tank.webp": Vector2(40, 0),
}

static var _cache: Dictionary = {}


static func slot_size() -> Vector2:
	return Vector2(CASE_SIZE, CASE_SIZE)


static func atlas_for(portrait_path: String) -> AtlasTexture:
	if portrait_path.is_empty():
		return null
	if _cache.has(portrait_path):
		return _cache[portrait_path] as AtlasTexture
	if not ResourceLoader.exists(portrait_path):
		return null
	var source: Texture2D = load(portrait_path) as Texture2D
	if source == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = source
	atlas.region = compute_region(source, portrait_path)
	atlas.filter_clip = true
	_cache[portrait_path] = atlas
	return atlas


static func compute_region(source: Texture2D, portrait_path: String) -> Rect2:
	var tex_w: float = float(source.get_width())
	var tex_h: float = float(source.get_height())
	if tex_w < 1.0 or tex_h < 1.0:
		return Rect2(0, 0, 1, 1)
	var file_name: String = portrait_path.get_file()
	if REGION_RECTS.has(file_name):
		return _clamp_region_to_texture(REGION_RECTS[file_name] as Rect2, tex_w, tex_h)
	var side: float = minf(DEFAULT_SIDE, minf(tex_w, tex_h))
	var origin: Vector2 = DEFAULT_ORIGIN
	if REGION_ORIGINS.has(file_name):
		origin = REGION_ORIGINS[file_name] as Vector2
	elif tex_w < DEFAULT_SIDE or tex_h < DEFAULT_SIDE:
		# Texture plus petite : carré max centré horizontalement, collé en haut.
		origin = Vector2((tex_w - side) * 0.5, 0.0)
	var x: float = clampf(origin.x, 0.0, maxf(0.0, tex_w - side))
	var y: float = clampf(origin.y, 0.0, maxf(0.0, tex_h - side))
	# Si le côté a été réduit, recentrer horizontalement quand l'origine serait hors cadre.
	if side < DEFAULT_SIDE - 0.5:
		x = clampf((tex_w - side) * 0.5, 0.0, maxf(0.0, tex_w - side))
		y = clampf(minf(origin.y, tex_h - side), 0.0, maxf(0.0, tex_h - side))
	return Rect2(x, y, side, side)


static func _clamp_region_to_texture(wanted: Rect2, tex_w: float, tex_h: float) -> Rect2:
	var x0: float = clampf(wanted.position.x, 0.0, tex_w)
	var y0: float = clampf(wanted.position.y, 0.0, tex_h)
	var x1: float = clampf(wanted.position.x + wanted.size.x, 0.0, tex_w)
	var y1: float = clampf(wanted.position.y + wanted.size.y, 0.0, tex_h)
	var w: float = maxf(1.0, x1 - x0)
	var h: float = maxf(1.0, y1 - y0)
	return Rect2(x0, y0, w, h)


static func clear_cache() -> void:
	_cache.clear()
