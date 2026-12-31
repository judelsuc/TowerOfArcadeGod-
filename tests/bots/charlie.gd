extends BotBase
## Regarde la foule 4 s puis clique sur la personne habillée comme le modèle.

var seen := 0

func tick(_f: int) -> void:
	if g.found_t > 0.0:
		seen = 0
		return
	seen += 1
	if seen != 240:
		return
	for p in g.people:
		if not p.has("prop") and p.shirt == Color("7a35c4") and p.stripe == Color("ffd83a") and p.hat == Color("7a35c4") and p.glasses:
			click(p.pos + Vector2(0, -34))
