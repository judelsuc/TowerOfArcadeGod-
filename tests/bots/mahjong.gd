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
		return
	if g.selected < 0:
		click(_corner(pair[0]))
	second = _corner(pair[1])

## Point visible d'une tuile libre : aucune tuile ne la couvre.
func _corner(i: int) -> Vector2:
	return g.tile_pos(g.tiles[i]) + Vector2(g.TW, g.TH) / 2
