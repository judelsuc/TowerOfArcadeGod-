extends Node
## godot --headless --path . res://tests/variants.tscn
## Vérifie la promesse : 100 variations différentes par jeu, annoncées par un texte qui tient à l'écran.

func _ready() -> void:
	var missing: PackedStringArray = []
	var bad := 0
	for id in StyleRegistry.FAMILIES.size():
		var fam: String = StyleRegistry.FAMILIES[id]
		if Variants.rules(id).is_empty():
			missing.append(fam)
			continue
		var seen := {}
		var longest := ""
		for s in Variants.COUNT:
			seen[str(Variants.pick(id, s))] = true
			for lang in ["fr", "en"]:
				SaveSystem.lang = lang
				var t := Variants.text(id, s)
				longest = t if t.length() > longest.length() else longest
				for c in t:
					if not UiTheme.font().has_char(c.unicode_at(0)):
						print("KO %s : caractère « %s » absent de la police" % [fam, c])
						bad += 1
		var ok := seen.size() == Variants.COUNT and longest.length() <= 140
		bad += int(not ok)
		print("%s %s : %d combinaisons, %d variations différentes sur 100, texte le plus long %d : %s" % ["OK" if ok else "KO", fam, Variants.all(id).size(), seen.size(), longest.length(), longest])
	print("VARIANTS %s : %d jeux faits, sans RULES %d : %s" % ["OK" if bad == 0 and missing.is_empty() else "INCOMPLET" if bad == 0 else "ECHEC", 100 - missing.size(), missing.size(), " ".join(missing)])
	get_tree().quit(bad)
