class_name LoreDB
extends RefCounted

const PATH := "res://lore/lore.json"
const CHALLENGES := [
	"%s vous accueille. Serez-vous de taille à le défier ? / %s welcomes you. Are you worthy to face it?",
	"%s se dresse devant vous. Osez-vous le défier ? / %s stands before you. Dare you challenge it?",
	"Le dieu %s vous attend. Saurez-vous triompher ? / God %s awaits you. Will you triumph?",
	"%s ouvre ses portes. Relèverez-vous son épreuve ? / %s opens its gates. Will you rise to its trial?",
	"Attention, %s ne pardonne pas. / Beware, %s shows no mercy.",
	"%s vous observe du haut de la tour. / %s watches you from the top of the tower.",
	"Défi lancé par %s. À vous de jouer. / Challenge issued by %s. Your move.",
	"%s vous tend la main... / %s extends a hand to you...",
	"Le regard de %s se pose sur vous. / The gaze of %s falls upon you.",
	"%s sourit. L'épreuve commence. / %s smiles. The trial begins.",
	"Vous entrez dans le domaine de %s. / You enter the domain of %s.",
	"%s murmure votre nom. / %s whispers your name.",
	"Face à %s, il n'y a pas de retour possible. / Before %s, there is no turning back.",
	"%s vous défie du regard. / %s challenges you with its gaze.",
	"L'ombre de %s s'étend sur l'étage. / The shadow of %s stretches across the floor.",
	"%s : « Prouve ta valeur, pèlerin. » / %s: 'Prove your worth, pilgrim.'",
	"Bienvenue chez %s. Survivrez-vous ? / Welcome to %s. Will you survive?",
	"%s dégaine ses épreuves. / %s draws its trials.",
	"Le sceau de %s est brisé. L'étage s'ouvre. / The seal of %s is broken. The floor opens.",
	"Dernier avertissement avant %s. / Final warning before %s.",
]

const VARIANTS := [
	"Variante #%d — le dieu a corrompu cette épreuve. / Variant #%d — the god corrupted this trial.",
	"Épreuve miroir. / Mirror trial.",
	"Niveau béni : ennemis plus lents. / Blessed level: slower enemies.",
	"Épreuve rapide : le temps presse. / Rush trial: time is short.",
]

const GOD_SYL_A := ["Xar", "Zeph", "Glor", "Nyx", "Tor", "Vex", "Kor", "Aeth", "Dra", "On", "Bel", "Mor"]
const GOD_SYL_B := ["a", "io", "e", "ys", "o", "u", "ae", "i"]
const GOD_SYL_C := ["n", "k", "r", "th", "x", "m", "l", "s", "gon", "dor"]

static var _cache: Dictionary = {}

static func god_name(rng: RandomNumberGenerator) -> String:
	var n: String = GOD_SYL_A[rng.randi_range(0, GOD_SYL_A.size() - 1)] + GOD_SYL_B[rng.randi_range(0, GOD_SYL_B.size() - 1)] + GOD_SYL_C[rng.randi_range(0, GOD_SYL_C.size() - 1)]
	return n.capitalize()

static func _lang_idx() -> int:
	return 1 if SaveSystem.lang == "en" else 0

static func _pick(bilingual: String) -> String:
	var parts := bilingual.split(" / ")
	return parts[min(_lang_idx(), parts.size() - 1)]

static func god_epithet(style_id: int) -> String:
	_load()
	var entry: Dictionary = _cache.get(str(style_id % StyleRegistry.FAMILIES.size()), _cache.get("default", {}))
	var domain: String = entry.get("domain", "l'arcade / arcade")
	if SaveSystem.lang == "en":
		return "god of %s" % domain.split(" / ")[min(1, domain.split(" / ").size() - 1)]
	return "dieu/déesse de %s" % domain.split(" / ")[0]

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
	return template % rng.randi_range(1, 100)

static func random_challenge(rng: RandomNumberGenerator, god: String) -> String:
	var template: String = _pick(CHALLENGES[rng.randi_range(0, CHALLENGES.size() - 1)])
	return template % god
