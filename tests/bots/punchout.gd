extends BotBase
## Esquive (du bon côté), pare ou contre à tour de rôle, ignore les feintes, frappe pendant l'ouverture, dépense ses étoiles.

var n := 0
var last := ""

func tick(_f: int) -> void:
	if g.e_state != last:
		last = g.e_state
		if last == "tell":
			n += 1
	var way := n % 4
	if (g.e_red and way % 2 == 1) or (way == 3 and g.rules.guard == "none"):
		way -= 1
	var real: bool = g.e_state == "tell" and not g.e_fake
	hold("down", real and way == 3)
	if real and g.p_state == "ready":
		if way == 1 and g.e_t < 0.1:
			tap("accept")
		elif way % 2 == 0 and g.e_t < 0.2:
			tap("left" if (g.e_side > 0 if g.e_move == "swing" else way == 0) else "right")
	elif g.e_state == "open" and g.p_state in ["ready", "block"]:
		tap("c" if g.stars > 0 and g.e_open > 0.3 else "accept")
