class_name Variants
extends RefCounted
## Les 100 variations d'un jeu. Le jeu déclare ses règles variables :
## const RULES := {"axe": [["option", "texte français", "English text"], …], …}
## Chaque variation (data.seed) reçoit une combinaison à elle seule, lue par le jeu dans data.params.rules.axe.
## Un texte vide = le cas ordinaire, qu'on n'annonce pas. Combinaisons interdites :
## const RULES_OUT := [{"axe": "option", "autre": "option"}, …]

const COUNT := 100

static var _cache := {}

static func rules(style_id: int) -> Dictionary:
	return _script(style_id).get_script_constant_map().get("RULES", {})

static func _script(style_id: int) -> Script:
	return load((StyleRegistry.SCENES[StyleRegistry.family_of(style_id)] as String).replace(".tscn", ".gd"))

## Toutes les combinaisons permises, dans un ordre mélangé mais fixe.
static func all(style_id: int) -> Array:
	if _cache.has(style_id):
		return _cache[style_id]
	var axes := rules(style_id)
	var out: Array = [{}]
	for axis: String in axes:
		var next: Array = []
		for combo: Dictionary in out:
			for option: Array in axes[axis]:
				var c := combo.duplicate()
				c[axis] = option[0]
				next.append(c)
		out = next
	var banned: Array = _script(style_id).get_script_constant_map().get("RULES_OUT", [])
	out = out.filter(func(c: Dictionary) -> bool:
		return not banned.any(func(b: Dictionary) -> bool: return b.keys().all(func(k: String) -> bool: return c[k] == b[k])))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(StyleRegistry.family_of(style_id))
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: Dictionary = out[i]
		out[i] = out[j]
		out[j] = kept
	_cache[style_id] = out
	return out

static func pick(style_id: int, level_seed: int) -> Dictionary:
	var combos := all(style_id)
	return combos[posmod(level_seed, combos.size())]

## Ce qui change cette fois-ci, en clair.
static func text(style_id: int, level_seed: int) -> String:
	var axes := rules(style_id)
	var chosen := pick(style_id, level_seed)
	var out: PackedStringArray = []
	for axis: String in axes:
		for option: Array in axes[axis]:
			if option[0] == chosen[axis] and option[1] != "":
				out.append(option[1] if SaveSystem.lang == "fr" else option[2])
	return " · ".join(out)
