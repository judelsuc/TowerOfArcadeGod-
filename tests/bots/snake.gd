extends BotBase
## Va vers la nourriture par le plus court chemin libre.

const DIRS := {"left": Vector2i.LEFT, "right": Vector2i.RIGHT, "up": Vector2i.UP, "down": Vector2i.DOWN}

func _free(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < g.COLS and c.y < g.ROWS and not g.body.has(c)

func tick(_f: int) -> void:
	if not g.queue.is_empty():
		return
	var head: Vector2i = g.body[0]
	var first := {}
	var todo: Array = []
	for d in DIRS:
		if DIRS[d] != -g.dir and _free(head + DIRS[d]):
			first[head + DIRS[d]] = d
			todo.append(head + DIRS[d])
	var pick: String = first[todo[0]] if todo else ""
	while todo:
		var c: Vector2i = todo.pop_front()
		if c == g.food:
			pick = first[c]
			break
		for d in DIRS.values():
			if _free(c + d) and not first.has(c + d):
				first[c + d] = first[c]
				todo.append(c + d)
	if pick != "" and DIRS[pick] != g.dir:
		tap(pick)
