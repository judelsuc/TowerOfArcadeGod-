class_name LoreDB
extends RefCounted

const PATH := "res://lore/lore.json"
const CHALLENGES := [
	"%s vous attend. Ça fait déjà vingt minutes. / %s is waiting for you. For twenty minutes already.",
	"%s se dresse devant vous, puis se rassoit. / %s stands before you, then sits back down.",
	"%s a parié deux pièces contre vous. / %s bet two coins against you.",
	"%s ouvre ses portes. Essuyez vos pieds. / %s opens the gates. Wipe your feet.",
	"Attention, %s ne pardonne pas. Sauf avec un gâteau. / Beware, %s never forgives. Except for cake.",
	"%s vous observe du haut de la tour, avec des jumelles à l'envers. / %s watches you from the top of the tower, binoculars backwards.",
	"Défi lancé par %s, raté de peu, veuillez le ramasser. / %s threw down a challenge. Please pick it up.",
	"%s vous tend la main. Elle colle un peu. / %s extends a hand to you. It is a bit sticky.",
	"%s vous regarde droit dans les yeux et cligne en premier. / %s looks you straight in the eye and blinks first.",
	"%s sourit. Il y a de la salade entre ses dents. / %s smiles. There is salad in those teeth.",
	"Bienvenue chez %s. Les toilettes sont en panne. / Welcome to the home of %s. The toilet is out of order.",
	"%s murmure votre nom, mais se trompe. / %s whispers your name, and gets it wrong.",
	"Face à %s, impossible de reculer : le sol vient d'être lavé. / Facing %s, there is no going back: the floor is wet.",
	"%s vous défie, puis cherche ses lunettes. / %s challenges you, then looks for the missing glasses.",
	"%s a répété son entrée toute la nuit. Faites semblant d'avoir peur. / %s rehearsed this entrance all night. Please look scared.",
	"%s : « Prouve ta valeur ! Ou au moins ton ticket. » / %s: 'Prove your worth! Or at least your ticket.'",
	"%s avait prévu un discours, mais le chien l'a mangé. / %s had a speech ready, but the dog ate it.",
	"%s dégaine ses épreuves, et un mouchoir. / %s draws a trial, and a handkerchief.",
	"%s ne perd jamais. En tout cas, c'est ce que dit sa mère. / %s never loses. According to mum, anyway.",
	"Dernier avertissement : %s n'a pas encore pris son café. / Final warning: %s has not had coffee yet.",
]

const VARIANTS := [
	"Variante #%d — le dieu a corrompu cette épreuve. / Variant #%d — the god corrupted this trial.",
]

static var _cache: Dictionary = {}

## « Nom, dieu de … » du jeu, dans la langue choisie.
static func god(style_id: int) -> String:
	_load()
	return _pick(_cache.get(str(style_id % StyleRegistry.FAMILIES.size()), _cache["default"]).god)

static func _lang_idx() -> int:
	return 1 if SaveSystem.lang == "en" else 0

static func _pick(bilingual: String) -> String:
	var parts := bilingual.split(" / ")
	return parts[min(_lang_idx(), parts.size() - 1)]

static func _load() -> void:
	if not _cache.is_empty():
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	_cache = JSON.parse_string(f.get_as_text())
	f.close()

static func get_lore(style_id: int) -> Array:
	_load()
	var entry: Dictionary = _cache.get(str(style_id % StyleRegistry.FAMILIES.size()), _cache.get("default", {}))
	var anecdotes: Array = entry.get("anecdotes", ["Épreuve du dieu de l'arcade. / Trial of the arcade god."])
	var out: Array = []
	for a in anecdotes:
		out.append(_pick(a))
	return out

static func random_variant(rng: RandomNumberGenerator) -> String:
	var template: String = _pick(VARIANTS[rng.randi_range(0, VARIANTS.size() - 1)])
	var n := rng.randi_range(1, 100)
	return template % n if template.contains("%d") else template

static func random_challenge(rng: RandomNumberGenerator, god: String) -> String:
	var template: String = _pick(CHALLENGES[rng.randi_range(0, CHALLENGES.size() - 1)])
	return template % god
