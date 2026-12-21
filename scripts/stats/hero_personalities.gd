class_name HeroPersonalities
extends RefCounted

## Catalogue des personnalités (affichage uniquement : id, libellé, icône).
## Aucune règle de gameplay / stats.

const DEFAULT_ID := "pacifiste"

const _ENTRIES: Dictionary = {
	"pacifiste": {"label": "Pacifist", "icon": "pacifiste.png"},
	"brute": {"label": "Brute", "icon": "brute.png"},
	"erudit": {"label": "Scholar", "icon": "erudit.png"},
	"garde": {"label": "Guard", "icon": "garde.png"},
	"psycho": {"label": "Psycho", "icon": "psycho.png"},
	"voleur": {"label": "Thief", "icon": "voleur.png"},
}


static func ids() -> Array[String]:
	var out: Array[String] = []
	for key in _ENTRIES.keys():
		out.append(str(key))
	return out


static func is_valid(id: String) -> bool:
	return _ENTRIES.has(id)


static func label(id: String) -> String:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return ""
	return str((entry as Dictionary).get("label", ""))


static func icon_path(id: String) -> String:
	var entry: Variant = _ENTRIES.get(id, null)
	if entry == null:
		return ""
	var file: String = str((entry as Dictionary).get("icon", ""))
	if file == "":
		return ""
	return "res://assets/icons/personalities/%s" % file


static func normalize(id: String) -> String:
	if id == "" or not is_valid(id):
		return DEFAULT_ID
	return id
