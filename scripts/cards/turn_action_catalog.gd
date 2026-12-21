class_name TurnActionCatalog
extends RefCounted

## Catalogue des kinds d'action de tour et leur priorité de résolution (étape 2).
## COMBAT (1) → DEPLACEMENT (2) → STATS (3). GARDIEN = cas spécial (début de partie).

const CardDataScript := preload("res://scripts/cards/card_data.gd")


## Priorité numérique croissante = résolu plus tôt. GARDIEN hors course habituelle (4).
static func action_priority(kind: Variant) -> int:
	var k: int = int(kind)
	match k:
		int(CardDataScript.ActionKind.COMBAT):
			return 1
		int(CardDataScript.ActionKind.DEPLACEMENT):
			return 2
		int(CardDataScript.ActionKind.STATS):
			return 3
		int(CardDataScript.ActionKind.GARDIEN):
			return 4
		_:
			return 99


static func kind_label(kind: Variant) -> String:
	match int(kind):
		int(CardDataScript.ActionKind.COMBAT):
			return "COMBAT"
		int(CardDataScript.ActionKind.DEPLACEMENT):
			return "DEPLACEMENT"
		int(CardDataScript.ActionKind.STATS):
			return "STATS"
		int(CardDataScript.ActionKind.GARDIEN):
			return "GARDIEN"
		_:
			return "?"
