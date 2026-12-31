extends Node
## Bruitages : Sfx.play("laser"), Sfx.play("jump", 1.2) pour plus aigu.
## Les noms sont ceux des fichiers de assets/sounds (sans numéro : une variante est tirée au sort).
## Son hasard est à part et ne change rien au jeu. Un même nom ne repart pas avant GAP seconde.
## Fx ajoute seul les explosions, pièces et chocs ; Fx se tait si le jeu vient de jouer son propre son.

const DIR := "res://assets/sounds/"
const VOICES := 12
const GAP := 0.06
const VOLUME := -3.0
## Variantes numérotées 1..n ; les autres noms ont un seul fichier.
const VARIANTS := {"laser": 3, "boom": 3, "metal": 3, "drop": 2, "pluck": 2, "card": 3, "card_place": 2, "chip": 2,
	"slice": 2, "cloth": 2, "pot": 2, "step": 3, "gun": 2, "hit": 2, "swish": 2}
## Ces sons-là suffisent à marquer l'instant : Fx n'ajoute pas de choc par-dessus.
const LOUD := ["gem", "ok", "power", "life", "fanfare", "magic", "vanish", "slime", "boom", "bigboom", "metal", "hit", "hurt", "kick", "slice", "chop", "bump", "splash", "lose", "win", "glass"]
## Sons musicaux, joués toujours juste.
const TUNED := ["win", "lose", "life", "fanfare", "ok", "error", "coin", "gem", "select", "click"]
## Le téléphone vibre avec ces sons (millisecondes).
const BUZZ := {"hurt": 60, "bigboom": 90, "lose": 160, "win": 70, "life": 50}

var clock := 0.0
var counts := {}          # nom -> nombre de demandes (tests)
var _voices: Array[AudioStreamPlayer] = []
var _streams := {}
var _last := {}           # nom -> heure
var _any := -1.0
var _loud := -1.0
var _combo := 0
var _combo_t := -9.0
var _rng := RandomNumberGenerator.new()
var _motor := AudioStreamPlayer.new()
var _motor_t := -9.0
var _motor_pitch := 1.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	_motor.stream = _hum()
	add_child(_motor)
	for f in ResourceLoader.list_directory(DIR):
		if f.ends_with(".ogg"):
			_streams[f.get_basename()] = load(DIR + f)

func _process(delta: float) -> void:
	clock += delta
	if _motor.playing and clock - _motor_t > 0.12:
		_motor.stop()

## Bruit de moteur, à demander à chaque image ; il s'arrête seul. power : 0 au ralenti, 1 à fond.
func engine(power: float, base := 1.0) -> void:
	_motor_t = clock
	if not SaveSystem.sound_on:
		return
	var goal := base * lerpf(0.55, 1.9, clampf(power, 0.0, 1.3))
	if not _motor.playing:
		counts["engine"] = counts.get("engine", 0) + 1
		_motor_pitch = goal
		_motor.play()
	_motor_pitch = lerpf(_motor_pitch, goal, 0.15)
	_motor.pitch_scale = _motor_pitch
	_motor.volume_db = lerpf(-25.0, -19.0, clampf(power, 0.0, 1.0))

## Une boucle grave et un peu irrégulière : dents de scie à 70 Hz et à l'octave du dessous.
func _hum() -> AudioStreamWAV:
	var rate := 22050
	var n := rate / 5 * 2  # 0,4 s : nombre entier de périodes, la boucle ne claque pas
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var low := 0.0
	for turn in 2:  # le second tour part du filtre stabilisé
		for i in n:
			var s := float(i) / rate
			var v := fposmod(s * 70.0, 1.0) - 0.5 + 0.8 * (fposmod(s * 35.0, 1.0) - 0.5)
			low = lerpf(low, v * (1.0 + 0.25 * sin(TAU * 17.5 * s)), 0.12)
			bytes.encode_s16(i * 2, int(clampf(low, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w

func play(sound: String, pitch := 1.0, db := 0.0) -> void:
	_any = clock
	if sound in LOUD:
		_loud = clock
	_emit(sound, pitch, db)

func _emit(sound: String, pitch: float, db: float) -> void:
	if clock - _last.get(sound, -9.0) < GAP:
		return
	_last[sound] = clock
	counts[sound] = counts.get(sound, 0) + 1
	if BUZZ.has(sound):
		TouchControls.vibrate(BUZZ[sound])
	var file := sound
	if VARIANTS.has(sound):
		file += str(_rng.randi_range(1, VARIANTS[sound]))
	if not _streams.has(file):
		push_error("Bruitage inconnu : %s" % sound)
		return
	if not SaveSystem.sound_on:
		return
	var v := _free_voice()
	v.stream = _streams[file]
	v.pitch_scale = pitch if sound in TUNED else pitch * _rng.randf_range(0.94, 1.06)
	v.volume_db = VOLUME + db
	v.play()

## Une voix libre, sinon celle qui joue depuis le plus longtemps.
func _free_voice() -> AudioStreamPlayer:
	var best := _voices[0]
	for v in _voices:
		if not v.playing:
			return v
		if v.get_playback_position() > best.get_playback_position():
			best = v
	return best

## Sons déduits des effets visuels, du plus au moins important. Appelé par Fx.
func auto(kind: String, size := 1.0) -> void:
	match kind:
		"boom":
			if clock - _loud > 0.02:
				_emit("bigboom" if size >= 1.8 else "boom", clampf(1.25 - 0.25 * size, 0.8, 1.2), 0.0 if size >= 0.8 else -4.0)
		"coin":
			if clock - _any > 0.02:
				# Gains enchaînés : la note monte.
				_combo = mini(_combo + 1, 7) if clock - _combo_t < 0.7 else 0
				_combo_t = clock
				_emit("coin", pow(2.0, _combo / 12.0), 0.0)
		"shake":
			if clock - (_loud if size >= 6.0 else _any) > 0.02:
				_emit("hurt" if size >= 6.0 else "bump", 1.0, 0.0)
		"pop":
			if clock - _any > 0.02:
				_emit("drop", 1.0, -3.0)
