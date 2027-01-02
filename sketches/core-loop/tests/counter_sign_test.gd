# smoke: timeout=120s (a machine built against the pilot wears a sign that faces the ball and lies flat while it warns)
extends SceneTree
# guards: src/presentation/counter_sign.gd _look

const Combat := preload("res://src/combat/combat.gd")
const CounterSign := preload("res://src/presentation/counter_sign.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const Nemesis := preload("res://src/combat/nemesis.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

# `--plant-stands` leaves the sign up while the machine warns, `--plant-first` has it in the first world too, `--plant-size` counts a
# big machine's size twice.

const STEP_S := 0.1
const KIND := "burrower"
# The first pilot, and a machine that is built against it.
const PILOT := 0
# A crew's leader.
const BIG := 1.8
const FOE := "plated_brute"
# Crowds are what this pilot is weak against, and no crew of that world is one.
const NO_FOE := [["runner_gunner", 3]]


class Machine extends "res://src/combat/enemy.gd":
	var warns := false
	var ball := Vector3.ZERO

	func gives_warning() -> bool:
		return warns

	func faced_ball() -> Vector3:
		return ball


var _t := T.new("counter_sign_test")


func _initialize() -> void:
	_who_wears_it()
	_how_it_stands.call_deferred()


func _who_wears_it() -> void:
	var first := 2 if "--plant-first" in OS.get_cmdline_user_args() else 1
	var _ok := _t.check("none in the first world", not Nemesis.wears_sign("demolitions_caster", KIND, first))
	for pilot: String in Nemesis.PILOT:
		var wearers := Nemesis.KIND_AXES.keys().filter(func(kind: String) -> bool: return Nemesis.wears_sign(pilot, kind, 2))
		_ok = _t.check(pilot + " meets some, never a whole crowd, and never every kind",
			not wearers.is_empty() and not wearers.any(func(kind: String) -> bool: return kind in Nemesis.CROWDS)
				and wearers.size() * 2 < Nemesis.KIND_AXES.size(), "%s" % [wearers])
	for stage in range(ParkDefs.COUNT):
		var row: Dictionary = ParkDefs.of(stage + 1)
		var world: int = row["world"]
		var packs: Array = row["packs"]
		for pilot: String in Nemesis.PILOT:
			if world >= Nemesis.FROM_WORLD and not [pilot, world] in NO_FOE:
				_ok = _t.check("%s meets one in the crews of stage %d" % [pilot, stage + 1], packs.any(func(pack: Dictionary) -> bool:
					var kinds: Array = pack["kinds"]
					return kinds.any(func(kind: String) -> bool: return Nemesis.wears_sign(pilot, kind, world))))
	_ok = _t.check("a pilot without a foe sees none", not Nemesis.wears_sign("nobody", KIND, 2))


func _how_it_stands() -> void:
	var machine := Machine.new()
	machine.kind = KIND
	root.add_child(machine)
	machine.ball = Vector3(20.0, 0.0, 0.0)
	var worn: CounterSign = CounterSign.mount(machine)
	var top: float = machine.half_height
	var _ok := _t.check("it stands over the machine", worn.position.y + CounterSign.POST > top, "%.2f over %.2f" % [worn.position.y, top])
	_ok = _t.near("it shows the ball its face", worn.global_basis.z.dot(Vector3.RIGHT), 1.0, 0.01)
	machine.ball = Vector3(0.0, 0.0, -20.0)
	_run_on(worn)
	_ok = _t.near("and turns after it", worn.global_basis.z.dot(Vector3.FORWARD), 1.0, 0.02)
	_ok = _t.near("upright", worn.upright(), 1.0, 0.02)
	machine.warns = not "--plant-stands" in OS.get_cmdline_user_args()
	_run_on(worn)
	_ok = _t.near("flat while the machine warns", worn.upright(), 0.0, 0.02)
	machine.warns = false
	_run_on(worn)
	_ok = _t.near("up again after it", worn.upright(), 1.0, 0.02)
	var _again := CounterSign.mount(machine, true)
	_ok = _t.check("a machine wears one at most", machine.find_children("*", "", true, false).filter(
		func(node: Node) -> bool: return node is CounterSign).size() == 1)
	CounterSign.take_off(machine)
	_ok = _t.check("and none when it is taken off", not machine.has_node(NodePath(CounterSign.NAME)))
	machine.queue_free()
	await _in_the_game()
	quit(_t.verdict())


func _in_the_game() -> void:
	var game := Measurement.MeasurementGame.new()
	game.test_mode = true
	root.add_child(game)
	while not game.ticked:
		await physics_frame
	Measurement.prepare(game, PILOT)
	var combat: Combat = game.get("combat")
	var world: Node = game.get("world")
	var director: Director = world.get("director")
	var _ok := true
	for row: Array in [[1, FOE, false], [2, FOE, true], [2, "hooker", false]]:
		director.world = row[0]
		var met := combat.spawn_enemy(String(row[1]), Measurement.BALL + Vector3.FORWARD * 20.0)
		_ok = _t.eq("%s in world %d" % [row[1], row[0]], met.has_node(NodePath(CounterSign.NAME)), row[2])
	director.world = Nemesis.FROM_WORLD
	for kind: String in Nemesis.KIND_AXES:
		# The burrower waits under the ground.
		if kind in Nemesis.CROWDS or kind == KIND:
			continue
		var size := 2.25 if "--plant-size" in OS.get_cmdline_user_args() else 1.0
		var big := combat.spawn_enemy(kind, Measurement.BALL + Vector3.FORWARD * 20.0, "", Vector3.INF, 1.0, 2, {"kind": kind, "size": BIG})
		CounterSign.take_off(big)
		var worn: CounterSign = CounterSign.mount(big as EnemyBase)
		worn.position.y *= size
		var top := _top_of(big)
		var ring: Node3D = worn.get_child(1)
		var from := worn.position.y + ring.position.y
		_ok = _t.check("over a big %s the ring is clear of it, and near" % kind, from > top - 0.02 and from < top + 1.0,
			"%.2f over %.2f" % [from, top])
		big.queue_free()
	var heights: Array[float] = []
	for affix: String in ["", "rail"]:
		var met := combat.spawn_enemy(FOE, Measurement.BALL + Vector3.FORWARD * 20.0, affix, Vector3.INF, 1.0, 2)
		var worn: Node3D = met.get_node(NodePath(CounterSign.NAME))
		heights.append(worn.position.y)
	_ok = _t.near("an elite wears it over its crown", heights[1] - heights[0], CounterSign.OVER_CROWN, 0.3)


# The highest point of what is drawn of it, over its middle, at size 1.
func _top_of(machine: Node3D) -> float:
	var top := 0.0
	for part: MeshInstance3D in machine.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and part.is_visible_in_tree() and not part.get_parent() is CounterSign:
			var box := machine.global_transform.affine_inverse() * part.global_transform * part.get_aabb()
			top = maxf(top, box.end.y)
	return top


func _run_on(worn: CounterSign) -> void:
	for i in 20:
		worn._process(STEP_S)
