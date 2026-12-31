extends RefCounted
## Bruitages des jeux de combat et d'adresse : Snd.play(self, "hit"). Passe par Sfx.

const NAMES := {"big": "boom", "good": "ok"}

static func play(_node: Node, name: String, pitch := 1.0) -> void:
	Sfx.play(NAMES.get(name, name), pitch)
