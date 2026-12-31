class_name GameInfo
extends RefCounted
## Lit la constante INFO d'un jeu : {"title", "fr", "en", "goal_fr", "goal_en"}.

static func of(style_id: int) -> Dictionary:
	var path: String = StyleRegistry.SCENES[StyleRegistry.family_of(style_id)]
	var script := load(path.replace(".tscn", ".gd")) as Script
	return script.get_script_constant_map().get("INFO", {})

static func title(style_id: int) -> String:
	return of(style_id).get("title", StyleRegistry.family_of(style_id).capitalize())

static func controls(style_id: int) -> String:
	return of(style_id).get(SaveSystem.lang, "")

static func goal(style_id: int) -> String:
	return of(style_id).get("goal_" + SaveSystem.lang, "")

## Un jeu sans INFO n'est pas encore réparé : il reste jouable en entraînement, mais ne sort pas dans une partie.
static func repaired(style_id: int) -> bool:
	return not of(style_id).is_empty()

static func repaired_ids() -> Array:
	return range(StyleRegistry.FAMILIES.size()).filter(repaired)
