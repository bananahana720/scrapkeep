extends SceneTree

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

# guards: src/build/build.gd shell_air_factor _card_steers

# An upgrade does in every world what its card says: the sharper air steering of Face Runner, Smoke Trail and Second Wind
# is the same in the first world and a later one, and no game script reads which world a tree is in to decide an effect.
# The three conditions (vault window, glide, sprint) are set on Build and the kit; the inputs that raise them are the
# hotwire_s4, hotwire_k5 and hotwire_r6 tests'.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# These build the tree, replay it or look up its row.
const KEEPS_THE_TREE: Array[String] = ["res://src/core/upgrade_tree.gd", "res://src/core/tree_ahead.gd",
	"res://src/core/flow.gd", "res://src/world/world.gd", "res://src/ui/ability_slots.gd"]
const HANDS_IT_OVER := "res://src/movement/player_ball.gd"

# upgrade, pilot, the picks that reach it, what raises the condition.
const CARDS: Array = [
	["s_face_runner", "pylon_engineer", ["s_static_flutter", "s_face_runner"], "vault"],
	["k_smoke_trail", "demolitions_caster", ["k_keg", "k_smoke_trail"], "glide"],
	["r_second_wind", "runner_gunner", ["r_big_iron", "r_second_wind"], "sprint"],
]

var _t := T.new("upgrade_cards_every_world_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_no_effect_asks_the_tree()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for card: Array in CARDS:
		_steers(card[0], card[1], card[2], card[3])
	var code := _t.verdict()
	_game.free()
	quit(code)


func _steers(upgrade: String, pilot: String, picks: Array, condition: String) -> void:
	var first := _factor(pilot, picks, condition, true, true)
	var later := _factor(pilot, picks, condition, false, true)
	var off := _factor(pilot, picks, condition, false, false)
	var rest: float = _game.build.shell_rest_factor()
	var said := "first world %.2f, later world %.2f, builds off %.2f, rest %.2f" % [first, later, off, rest]
	_t.check("%s: held for the check" % upgrade, upgrade in _game.player.tree.picks, str(_game.player.tree.picks))
	_t.check("%s: sharper in the first world (%s)" % [upgrade, condition], first > rest, said)
	_t.check("%s: the same in a later world" % upgrade, is_equal_approx(later, first), said)
	_t.check("%s: rest with world_one_builds off" % upgrade, is_equal_approx(off, rest), said)


# The picks are made in the first world; a later world keeps them and the tree says so.
func _factor(pilot: String, picks: Array, condition: String, first_world: bool, builds: bool) -> float:
	_game.tuning.set_option("world_one_builds", "on")
	_game.tuning.set_option("hotwire_shell", "on")
	var def: Resource = ClassDef.by_id(pilot)
	_game.run.class_def = def
	_game.player.fit_class(def)
	var tree = _game.player.tree
	tree.reset(pilot)
	tree.max_depth = 2
	tree.world_one = true
	for id: String in picks:
		tree.open_checkpoint()
		tree.pick(id)
	tree.world_one = first_world
	_game.tuning.set_option("world_one_builds", "on" if builds else "off")
	var build = _game.build
	var kit = _game.player.kit
	kit.gliding = false
	kit.sprinting = false
	build.recompute()
	match condition:
		"vault":
			_game.events.vault_kicked.emit(_game.player.ball_position(), 20.0)
		"glide":
			kit.gliding = true
		"sprint":
			kit.sprinting = true
	var factor: float = build.shell_air_factor()
	kit.gliding = false
	kit.sprinting = false
	return factor


# A tree's world_one says which table its picks came from. An effect that asks it stops working in the second world.
func _no_effect_asks_the_tree() -> void:
	# Any property of that name, so a tree held under another name is seen too; Tuning's world_one() is a call.
	var read := RegEx.create_from_string("(\\.|\\btree\\(\\)\\.)world_one\\b(?!\\s*\\()")
	var set_it := RegEx.create_from_string("\\.world_one\\s*=(?!=)")
	var offenders: Array[String] = []
	var seen := 0
	var folders: Array[String] = ["res://src"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file: String in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd"):
				continue
			seen += 1
			var path := folder.path_join(file)
			if path in KEEPS_THE_TREE:
				continue
			var lines := FileAccess.get_file_as_string(path).split("\n")
			for i: int in lines.size():
				if not "world_one" in lines[i]:
					continue
				var code := _code(lines[i])
				if path == HANDS_IT_OVER:
					code = set_it.sub(code, " =", true)
				if read.search(code) != null:
					offenders.append("%s:%d" % [path, i + 1])
	_t.check("the scan saw the game's scripts", seen > 500, "%d files" % seen)
	_t.check("no effect asks the tree which world it is in", offenders.is_empty(), ", ".join(offenders))


# The line without its comment; a "#" inside a string stays.
static func _code(line: String) -> String:
	var quote := ""
	var i := 0
	while i < line.length():
		var c := line[i]
		if quote != "":
			if c == "\\":
				i += 1
			elif c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "#":
			return line.left(i)
		i += 1
	return line
