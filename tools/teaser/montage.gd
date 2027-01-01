extends Node2D
## Compose la bande-annonce à partir de plan.json et des images de film.gd.
## godot --path . --fixed-fps 30 --resolution 1920x1080 res://tools/teaser/montage.tscn -- <plan.json> <clips> <sortie> [image,image…]

const FPS := 30.0
var plan: Dictionary
var clips := ""
var out := ""
var only: Array = []
var n := 0
var t := 0.0
var cache_path := ""
var tex: ImageTexture
var counts := {}

func _ready() -> void:
	get_window().content_scale_size = Vector2i(960, 540)
	var a := OS.get_cmdline_user_args()
	plan = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	clips = a[1]
	out = a[2]
	if a.size() > 3:
		only = Array(a[3].split(",")).map(func(x: String) -> int: return int(float(x) * FPS))
	for f in DirAccess.get_files_at(clips):
		if f.ends_with(".jpg"):
			var c := f.substr(0, f.rfind("_"))
			counts[c] = counts.get(c, 0) + 1
	RenderingServer.frame_post_draw.connect(_grab)
	_go()

func _go() -> void:
	var i: int = only[n] if only and n < only.size() else n
	if (only and n >= only.size()) or i >= int(plan.length * FPS):
		get_tree().quit()
		return
	t = i / FPS + 0.0005
	queue_redraw()

func _grab() -> void:
	if get_tree().get_frame() < 3:
		return
	get_viewport().get_texture().get_image().save_jpg("%s/%05d.jpg" % [out, n], 0.95)
	n += 1
	_go()

func _frame(clip: String, i: int) -> void:
	var p := "%s/%s_%03d.jpg" % [clips, clip, clampi(i, 0, counts.get(clip, 1) - 1)]
	if p != cache_path:
		cache_path = p
		tex = ImageTexture.create_from_image(Image.load_from_file(p))

func _draw() -> void:
	draw_rect(Rect2(-50, -50, 1060, 640), Color.BLACK)
	for s: Dictionary in plan.shots:
		if t >= s.t and t < s.t + s.d:
			_shot(s, t - s.t)
			break
	for x: Dictionary in plan.texts:
		if t >= x.t and t < x.t + x.d:
			_text(x, t - x.t)

func _shot(s: Dictionary, u: float) -> void:
	if s.clip == null:
		return
	var fx: String = s.fx
	_frame(s.clip, int(s.at + u * FPS * s.speed))
	var boom := "boum" in fx
	var zoom := 1.0 + (0.035 * u if "zoom" in fx else 0.0)
	var shake := Vector2.ZERO
	if boom:
		shake = Vector2(sin(u * 91.0), cos(u * 77.0)) * 16.0 * maxf(0.0, 1.0 - u * 1.6)
		zoom = 1.06
	draw_set_transform(Vector2(480, 270) * (1.0 - zoom) + shake, 0.0, Vector2(zoom, zoom))
	# Les films font 960x580 : on coupe la barre du bas, ou un peu de chaque côté.
	var top := 16.0 if "haut" in fx else 0.0
	var tint := Color(0.5, 0.5, 0.56) if "gris" in fx else (Color(0.6, 0.6, 0.6) if "sombre" in fx else Color.WHITE)
	draw_texture_rect_region(tex, Rect2(0, 0, 960, 540), Rect2(0, top * 2.0, 1920, 1080), tint)
	draw_set_transform(Vector2.ZERO)
	if "bas" in fx:
		Art.gradient(self, Rect2(0, 380, 960, 160), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.95))
	if "barres" in fx:
		draw_rect(Rect2(0, 0, 960, 38), Color.BLACK)
		draw_rect(Rect2(0, 502, 960, 38), Color.BLACK)
	if "fondu" in fx:
		draw_rect(Rect2(0, 0, 960, 540), Color(0, 0, 0, maxf(clampf(1.0 - u / 0.35, 0.0, 1.0), clampf(1.0 - (s.d - u) / 0.2, 0.0, 1.0))))
	if "flash" in fx or boom:
		draw_rect(Rect2(0, 0, 960, 540), Color(1, 1, 1, clampf((1.0 if boom else 0.45) - u * (1.6 if boom else 4.0), 0.0, 1.0)))

func _text(x: Dictionary, u: float) -> void:
	var f := UiTheme.font()
	var size := int(x.size)
	var lines: PackedStringArray = x.s.split("\n")
	var scale_ := 1.0
	var alpha := 1.0
	if x.style == "slam":
		scale_ = 1.0 + 0.9 * pow(clampf(1.0 - u / 0.13, 0.0, 1.0), 2.0)
	elif x.style == "fixe":
		alpha = clampf(u / 0.12, 0.0, 1.0)
	var left := int(u * 34.0) if x.style == "type" else 9999
	for i in lines.size():
		var full := f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var base := Vector2(x.x, x.y + i * size * 1.55)
		draw_set_transform(base, 0.0, Vector2(scale_, scale_))
		var p := Vector2(-full / 2.0 if x.align == 0 else 0.0, 0)
		var s: String = lines[i].substr(0, maxi(0, left))
		left -= lines[i].length()
		draw_string_outline(f, p + Vector2(0, size * 0.1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(6, size / 3), Color(0.03, 0.02, 0.09, alpha))
		draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(Color(x.color), alpha))
	draw_set_transform(Vector2.ZERO)
