extends BotBase
## Regarde la foule 4 s puis montre la personne habillée comme le portrait, ou les deux jumeaux.

var seen := 0

func _people() -> Array:
	return g.people.filter(func(p: Dictionary) -> bool: return not p.has("prop"))

func _find() -> Array:
	if g.rules.who != "twins":
		return _people().filter(func(p: Dictionary) -> bool: return g.same(p, g.model))
	var hats := _people().filter(func(p: Dictionary) -> bool: return p.hat != Color.TRANSPARENT)
	for i in hats.size():
		for j in i:
			if g.same(hats[i], hats[j]):
				return [hats[i], hats[j]]
	return []

func tick(_f: int) -> void:
	if g.found_t > 0.0:
		seen = 0
		return
	seen += 1
	if seen == 60 and not g.watches.is_empty():
		move_mouse(g.watches[0])
		click(g.watches[0])
		return
	if seen < 240 or seen % 30 != 0:
		return
	var them := _find()
	if them.is_empty():
		return
	var p: Dictionary = them[seen / 30 % them.size()]
	if g.turned(p):  # de dos : attendre qu'il se retourne
		return
	click(p.pos + Vector2(0, -34))
