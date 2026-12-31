extends BotBase
## Esquive, pare ou contre à tour de rôle, frappe pendant l'ouverture, dépense ses étoiles en uppercut.

var n := 0
var last := ""

func tick(_f: int) -> void:
	if g.e_state != last:
		last = g.e_state
		if last == "tell":
			n += 1
	var way := n % 4
	if g.e_red and way % 2 == 1:
		way -= 1
	hold("down", g.e_state == "tell" and way == 3)
	if g.e_state == "tell" and g.p_state == "ready":
		if way == 1 and g.e_t < 0.1:
			tap("accept")
		elif way % 2 == 0 and g.e_t < 0.2:
			tap("left" if way == 0 else "right")
	elif g.e_state == "open" and g.p_state in ["ready", "block"]:
		tap("c" if g.stars > 0 and g.e_open > 0.3 else "accept")
