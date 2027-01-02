extends BotBase
## Clique la première paire visible, à un rythme de joueur rapide.

var second := Vector2.INF

func tick(f: int) -> void:
	if f == 40:
		tap("accept")
	if f % 30 != 0:
		return
	if second != Vector2.INF:
		click(second)
		second = Vector2.INF
		return
	var pair: Array = g.find_pair()
	if pair.is_empty():
		_dig()
		return
	if pair.size() == 1:
		click(_corner(pair[0]))
		return
	for t in g.tiles:  # d'abord la tuile piégée, si sa sœur est libre
		for o in g.tiles:
			if t.fuse > 0 and g.can_pair(g.tiles.find(t), g.tiles.find(o)):
				pair = [g.tiles.find(t), g.tiles.find(o)]
	var then := _corner(pair[1])
	if g.selected < 0:
		click(_corner(pair[0]))
	if g.rules.mode != "tray":
		second = then

## Rien à assortir : avec la barquette, prendre la tuile libre la plus haute.
func _dig() -> void:
	var best := -1
	for i in g.tiles.size():
		if g.is_free(i) and (best < 0 or g.tiles[i].z > g.tiles[best].z):
			best = i
	if g.rules.mode == "tray" and best >= 0:
		click(_corner(best))

## Point visible d'une tuile libre : aucune tuile ne la couvre.
func _corner(i: int) -> Vector2:
	return g.tile_pos(g.tiles[i]) + Vector2(g.TW, g.TH) / 2
