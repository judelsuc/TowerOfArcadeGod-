extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const SHAPES := ["circle", "square", "triangle", "star", "diamond"]
const SHAPE_COLORS := ["ff5555", "55ff55", "5588ff", "ffcc00", "ff66ff", "66ffff", "ff8833"]

var items: Array = []
var target_shape := ""
var target_color := ""
var found := 0
var target := 8
var time_left := 60.0
var msg := ""

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	palette = data.params.get("palette", {})
	target = data.params.get("ch_target", 8)
	time_left = data.params.get("ch_time", 60.0)
	items.clear()
	var n := 60
	for i in n:
		items.append({
			"pos": Vector2(rng.randf_range(40, PW - 40), rng.randf_range(60, PH - 40)),
			"shape": SHAPES[rng.randi_range(0, SHAPES.size() - 1)],
			"color": SHAPE_COLORS[rng.randi_range(0, SHAPE_COLORS.size() - 1)],
			"r": rng.randf_range(10, 18),
			"found": false,
		})
	_new_target()
	found = 0
	msg = ""
	finished = false

func _new_target() -> void:
	var t: Dictionary = items[rng.randi_range(0, items.size() - 1)]
	target_shape = t.shape
	target_color = t.color
	msg = "Trouve / Find: %s %s" % [target_color, target_shape]

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		if found >= target:
			GameManager.add_score(150)
			level_won.emit()
		else:
			level_lost.emit()
		return
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position)

func _click(pos: Vector2) -> void:
	for it in items:
		if it.found:
			continue
		if it.pos.distance_to(pos) < it.r + 6:
			if it.shape == target_shape and it.color == target_color:
				it.found = true
				found += 1
				GameManager.add_score(20)
				if found >= target:
					finished = true
					GameManager.add_score(150)
					level_won.emit()
					return
				_new_target()
			else:
				time_left -= 3.0
			return

func _draw_shape(c: CanvasItem, shape: String, pos: Vector2, r: float, col: Color) -> void:
	match shape:
		"circle":
			c.draw_circle(pos, r, col)
		"square":
			c.draw_rect(Rect2(pos - Vector2(r, r), Vector2(r * 2, r * 2)), col)
		"triangle":
			c.draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(-r, r), pos + Vector2(r, r)]), col)
		"diamond":
			c.draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r), pos + Vector2(-r, 0)]), col)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2 + i * PI / 5
				var rr := r if i % 2 == 0 else r * 0.45
				pts.append(pos + Vector2(cos(a), sin(a)) * rr)
			c.draw_colored_polygon(pts, col)

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "101020"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for it in items:
		if it.found:
			continue
		_draw_shape(self, it.shape, it.pos, it.r, Color(it.color))
	for it in items:
		if it.found:
			_draw_shape(self, it.shape, it.pos, it.r, Color("333333"))
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 34), "%s   Trouvés / Found: %d/%d   Temps: %d" % [msg, found, target, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	_draw_shape(self, target_shape, Vector2(PW - 60, 26), 12, Color(target_color))
