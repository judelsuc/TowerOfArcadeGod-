class_name I18n
extends RefCounted

const STRINGS := {
	"fr": {
		"play": "Entrée : commencer une run (100 étages)",
		"quit": "Échap : quitter",
		"options": "O : options",
		"record": "Record : %d",
		"ladder_title": "LADDER (local) :",
		"ladder_empty": "aucune run enregistrée",
		"floor": "Étage %d/%d",
		"hud": "Score %d | Vies %d | Record %d",
		"gameover": "GAME OVER — Score : %d",
		"new_run": "Entrée : nouvelle run",
		"options_title": "OPTIONS",
		"language": "LANGUE",
		"music": "MUSIQUE",
		"back": "Échap : retour",
		"on": "ON",
		"off": "OFF",
		"begin": "Entrée : commencer l'étage",
	},
	"en": {
		"play": "Enter: start a run (100 floors)",
		"quit": "Esc: quit",
		"options": "O: options",
		"record": "Best: %d",
		"ladder_title": "LADDER (local):",
		"ladder_empty": "no run recorded yet",
		"floor": "Floor %d/%d",
		"hud": "Score %d | Lives %d | Best %d",
		"gameover": "GAME OVER — Score: %d",
		"new_run": "Enter: new run",
		"options_title": "OPTIONS",
		"language": "LANGUAGE",
		"music": "MUSIC",
		"back": "Esc: back",
		"on": "ON",
		"off": "OFF",
		"begin": "Enter: start the floor",
	},
}

static func t(key: String) -> String:
	var lang: String = SaveSystem.lang
	return STRINGS.get(lang, STRINGS["fr"]).get(key, key)
