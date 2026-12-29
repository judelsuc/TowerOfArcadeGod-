class_name StyleRegistry
extends RefCounted

const FAMILIES := ["shmup", "maze", "sokoban", "fight", "platformer", "rungun", "breakout", "pinball", "rhythm", "beatnup", "skate", "match3", "supercar", "solomon", "digdug", "loderunner", "motocross", "twinstick", "bomberman", "shmupv", "redbaron", "galaga", "angrybirds", "spindizzy", "marblemadness", "westphaser", "shufflepuck", "spyhunter", "spaceharrier", "punchout", "tetris", "solitaire", "demineur", "shoplifter", "moonpatrol", "enduro", "paperboy", "bioniccommando", "strider", "princeofpersia", "rickdangerous", "cairn", "outrun", "contra", "aliensyndrome", "hangon", "puyopuyo", "bombjack", "gauntlet", "pachinko", "rampage", "mahjong"]
const SCENES := {
	"shmup": "res://styles/shmup_horizontal/shmup_horizontal.tscn",
	"maze": "res://styles/maze/maze.tscn",
	"sokoban": "res://styles/sokoban/sokoban.tscn",
	"fight": "res://styles/fighting/fighting.tscn",
	"platformer": "res://styles/platformer/platformer.tscn",
	"rungun": "res://styles/rungun/rungun.tscn",
	"breakout": "res://styles/breakout/breakout.tscn",
	"pinball": "res://styles/pinball/pinball.tscn",
	"rhythm": "res://styles/rhythm/rhythm.tscn",
	"beatnup": "res://styles/beatnup/beatnup.tscn",
	"skate": "res://styles/skate/skate.tscn",
	"match3": "res://styles/match3/match3.tscn",
	"supercar": "res://styles/supercar/supercar.tscn",
	"solomon": "res://styles/solomon/solomon.tscn",
	"digdug": "res://styles/digdug/digdug.tscn",
	"loderunner": "res://styles/loderunner/loderunner.tscn",
	"motocross": "res://styles/motocross/motocross.tscn",
	"twinstick": "res://styles/twinstick/twinstick.tscn",
	"bomberman": "res://styles/bomberman/bomberman.tscn",
	"shmupv": "res://styles/shmup_vertical/shmup_vertical.tscn",
	"redbaron": "res://styles/redbaron/redbaron.tscn",
	"galaga": "res://styles/galaga/galaga.tscn",
	"angrybirds": "res://styles/angrybirds/angrybirds.tscn",
	"spindizzy": "res://styles/spindizzy/spindizzy.tscn",
	"marblemadness": "res://styles/marblemadness/marblemadness.tscn",
	"westphaser": "res://styles/westphaser/westphaser.tscn",
	"shufflepuck": "res://styles/shufflepuck/shufflepuck.tscn",
	"spyhunter": "res://styles/spyhunter/spyhunter.tscn",
	"spaceharrier": "res://styles/spaceharrier/spaceharrier.tscn",
	"punchout": "res://styles/punchout/punchout.tscn",
	"tetris": "res://styles/tetris/tetris.tscn",
	"solitaire": "res://styles/solitaire/solitaire.tscn",
	"demineur": "res://styles/demineur/demineur.tscn",
	"shoplifter": "res://styles/shoplifter/shoplifter.tscn",
	"moonpatrol": "res://styles/moonpatrol/moonpatrol.tscn",
	"enduro": "res://styles/enduro/enduro.tscn",
	"paperboy": "res://styles/paperboy/paperboy.tscn",
	"bioniccommando": "res://styles/bioniccommando/bioniccommando.tscn",
	"strider": "res://styles/strider/strider.tscn",
	"princeofpersia": "res://styles/princeofpersia/princeofpersia.tscn",
	"rickdangerous": "res://styles/rickdangerous/rickdangerous.tscn",
	"cairn": "res://styles/cairn/cairn.tscn",
	"outrun": "res://styles/outrun/outrun.tscn",
	"contra": "res://styles/contra/contra.tscn",
	"aliensyndrome": "res://styles/aliensyndrome/aliensyndrome.tscn",
	"hangon": "res://styles/hangon/hangon.tscn",
	"puyopuyo": "res://styles/puyopuyo/puyopuyo.tscn",
	"bombjack": "res://styles/bombjack/bombjack.tscn",
	"gauntlet": "res://styles/gauntlet/gauntlet.tscn",
	"pachinko": "res://styles/pachinko/pachinko.tscn",
	"rampage": "res://styles/rampage/rampage.tscn",
	"mahjong": "res://styles/mahjong/mahjong.tscn",
}

static func family_of(style_id: int) -> String:
	return FAMILIES[style_id % FAMILIES.size()]

static func get_scene(style_id: int) -> PackedScene:
	return load(SCENES[family_of(style_id)])
