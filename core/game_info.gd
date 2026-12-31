class_name GameInfo
extends RefCounted
## Lit la constante INFO d'un jeu : {"title", "title_en" (si différent), "fr", "en", "goal_fr", "goal_en"}.

static func of(style_id: int) -> Dictionary:
	var path: String = StyleRegistry.SCENES[StyleRegistry.family_of(style_id)]
	var script := load(path.replace(".tscn", ".gd")) as Script
	return script.get_script_constant_map().get("INFO", {})

static func title(style_id: int) -> String:
	var info := of(style_id)
	var title: String = info.get("title", StyleRegistry.family_of(style_id).capitalize())
	return info.get("title_en", title) if SaveSystem.lang == "en" else title

## Sur téléphone, les touches du clavier sont remplacées par le nom des boutons.
static func controls(style_id: int) -> String:
	var text: String = of(style_id).get(SaveSystem.lang, "")
	if not TouchControls.active or text == "":
		return text
	var labels := actions(style_id)
	var stick := "Joystick"
	if of(style_id).get("sides", false):
		stick = "Boutons < >" if SaveSystem.lang == "fr" else "Buttons < >"
	for swap in [["(Flèches|Arrows|← ?→|Gauche/droite|Left/right)", stick], ["(Clic|Souris)\\b", "Doigt"], ["(Click|Mouse)\\b", "Finger"]]:
		text = RegEx.create_from_string(swap[0]).sub(text, swap[1])
	for key in KEY_NAMES:
		if labels.has(key):
			var m := _key_text(text, key)
			if m:
				text = text.left(m.get_start()) + ("[%s]" % labels[key].to_upper() + ("" if labels[key] == m.get_string(1) else " " + m.get_string(1))) + text.substr(m.get_end(1))
			else:
				text += "   [%s]" % labels[key].to_upper()
	return text

const KEY_NAMES := {KEY_SPACE: "(?:Espace|Entrée|Space|Enter)", KEY_X: "(?:(?:Haut|Up) (?:ou|or) )?X(?: (?:ou|or) (?:Haut|Up))?", KEY_SHIFT: "(?:Maj|Shift)"}
## Noms trop longs pour un bouton, ou absents du texte des commandes.
const SHORT := {
	"passer en mode drapeau": "drapeau", "switch to flag mode": "flag", "sauter les tonneaux": "sauter", "jump over the barrels": "jump",
	"saisir et échanger": "saisir", "grab and swap": "grab", "marcher sans bruit": "sans bruit", "sneak without noise": "sneak",
	"lancer la balle magique": "balle", "throw the magic ball": "ball", "poser une bombe": "bombe", "drop a bomb": "bomb", "lâcher une bombe": "bombe",
	"attendre un tour": "attendre", "wait a turn": "wait", "boire une potion": "potion", "drink a potion": "potion", "potion magique": "potion",
	"magic potion": "potion", "lancer / lâcher le bras": "bras", "throw / release the arm": "arm", "planter un piton": "piton", "place a piton": "piton",
	"tirer aussi": "tirer", "also fires": "shoot", "tirer devant soi": "tirer", "shoot forward": "shoot", "tir automatique": "tirer", "auto-aim fire": "shoot",
	"lancer un journal": "journal", "throw a paper": "paper", "lancer la balle": "lancer", "launch the ball": "launch", "souffler une bulle": "bulle",
	"blow a bubble": "bubble", "machine gun": "shoot", "mitrailler": "tirer", "battre des ailes": "voler", "poing/arme": "poing", "punch/weapon": "punch",
	"pied/lancer": "pied", "kick/throw": "kick", "piocher": "creuser",
}

static func _key_text(text: String, key: int) -> RegExMatch:
	return RegEx.create_from_string("(?<!\\w)%s(?!\\w)[^:]{0,26}:\\s*(.+?)(?=\\s*[(,«!]|\\s{2,}|$)" % KEY_NAMES[key]).search(text)

## Ce que fait chaque bouton : {touche: nom}. Deux touches pour la même action : une seule est gardée.
static func actions(style_id: int) -> Dictionary:
	var text: String = of(style_id).get(SaveSystem.lang, "")
	var own: Dictionary = of(style_id).get("touch", {})
	var out := {}
	for key in KEY_NAMES:
		if own.has(key):
			out[key] = own[key][0 if SaveSystem.lang == "fr" else 1]
			continue
		var m := _key_text(text, key)
		if m:
			var label := m.get_string(1)
			label = SHORT.get(label, label)
			if not label in out.values():
				out[key] = label
	return out

static func goal(style_id: int) -> String:
	return of(style_id).get("goal_" + SaveSystem.lang, "")

## Un jeu sans INFO n'est pas encore réparé : il reste jouable en entraînement, mais ne sort pas dans une partie.
static func repaired(style_id: int) -> bool:
	return not of(style_id).is_empty()

static func repaired_ids() -> Array:
	return range(StyleRegistry.FAMILIES.size()).filter(repaired)

## Gardées en mémoire : une texture libérée avant l'affichage s'afficherait en blanc.
static var _pictures := {}

## Image du jeu (tools/vignettes.sh), ou null.
static func picture(style_id: int) -> Texture2D:
	var path := "res://assets/vignettes/%s.jpg" % StyleRegistry.family_of(style_id)
	if not _pictures.has(path):
		_pictures[path] = load(path) if ResourceLoader.exists(path) else null
	return _pictures[path]
