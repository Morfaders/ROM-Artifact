extends RefCounted
class_name HeroSheetTabs

## Logique onglets fiche (miroir web heroSheetTab.ts).

const TAB_PRINCIPAL := "principal"
const TAB_CLASSE := "classe"
const TAB_RACE := "race"
const TAB_SKIN := "skin"
const TAB_GROUP_TAX := "group_tax"

const TAB_LABELS: Dictionary = {
	TAB_PRINCIPAL: "MAIN",
	TAB_CLASSE: "CLASS",
	TAB_RACE: "RACE",
	TAB_SKIN: "SKIN",
	TAB_GROUP_TAX: "GROUP TAX",
}

const BASE_TAB_IDS: Array[String] = [
	TAB_PRINCIPAL,
	TAB_CLASSE,
	TAB_RACE,
	TAB_SKIN,
]


## L'onglet revient à Principal uniquement quand la fiche vient de s'ouvrir.
static func tab_when_open_changes(open: bool, was_open: bool, tab: String) -> String:
	if open and not was_open:
		return TAB_PRINCIPAL
	return tab


## Si Group Tax actif et héros non-chef → Principal.
static func tab_when_character_changes(tab: String, is_group_chef: bool) -> String:
	if tab == TAB_GROUP_TAX and not is_group_chef:
		return TAB_PRINCIPAL
	return tab


static func resolve_tab(open: bool, was_open: bool, tab: String, is_group_chef: bool) -> String:
	var next: String = tab_when_open_changes(open, was_open, tab)
	return tab_when_character_changes(next, is_group_chef)
