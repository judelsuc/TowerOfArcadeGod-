extends RefCounted
## Bruitages fabriqués : Snd.play(self, "hit"). Fréquence de départ, d'arrivée, durée, part de bruit, volume.

const RATE := 22050
const SOUNDS := {
	"hit": [220.0, 70.0, 0.12, 0.6, 0.7],
	"big": [140.0, 35.0, 0.4, 0.5, 0.9],
	"swish": [900.0, 300.0, 0.1, 0.95, 0.25],
	"jump": [260.0, 620.0, 0.14, 0.0, 0.35],
	"coin": [880.0, 1320.0, 0.22, 0.0, 0.35],
	"good": [520.0, 780.0, 0.16, 0.0, 0.35],
	"hurt": [330.0, 90.0, 0.28, 0.25, 0.5],
	"splash": [500.0, 120.0, 0.35, 0.95, 0.4],
	"tick": [1200.0, 1200.0, 0.03, 0.0, 0.25],
}
static var _cache := {}

static func play(node: Node, name: String, pitch := 1.0) -> void:
	if not _cache.has(name):
		_cache[name] = _make(SOUNDS[name])
	var p := AudioStreamPlayer.new()
	p.stream = _cache[name]
	p.pitch_scale = pitch
	p.volume_db = -5.0
	node.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

static func _make(d: Array) -> AudioStreamWAV:
	var n := int(d[2] * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var ph := 0.0
	var noise := 0.0
	for i in n:
		var k := float(i) / n
		ph += lerpf(d[0], d[1], k) / RATE
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.45)
		var v: float = lerpf(sin(ph * TAU) * 0.7 + signf(sin(ph * TAU)) * 0.3, noise * 1.6, d[3])
		bytes.encode_s16(i * 2, int(clampf(v * d[4] * pow(1.0 - k, 1.6), -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	return s
