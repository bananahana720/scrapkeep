# smoke: solo fixed-fps=90 timeout=120s
extends SceneTree

# The hot line cuts what it is swung through, once for each pass. At rest, or only pulling, it does nothing, and it never
# cuts the machine it hangs on. First the bare rule, then a real swing past three machines.
# PLANT --plant-always -> [60 Hz: a line that lies on a machine does not cut]
# PLANT --plant-no-swing -> [one swing cuts three machines under the line]

const T := preload("res://tests/support/t.gd")
const HotWire := preload("res://src/combat/hot_wire.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Combat := preload("res://src/combat/combat.gd")

const HOOK := Vector3(0.0, 1.0, -20.0)
const HALF_WAY := Vector3(0.0, 1.0, -10.0)
const REACH := 2.4


var t := T.new("hot_wire_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rule()
	await _real()
	quit(t.verdict())


func _rule() -> void:
	var always := T.plant_active("--plant-always")
	for hz: int in [60, 90, 120]:
		var delta := 1.0 / hz
		var _ok1 := t.eq("%d Hz: a line that lies on a machine does not cut" % hz, _pass(Vector3.ZERO, delta, always), 0.0)
		var _ok2 := t.eq("%d Hz: a line that only pulls does not cut" % hz, _pass(Vector3(0.0, 0.0, -25.0), delta, always), 0.0)
		var _ok3 := t.eq("%d Hz: a slow swing does not cut" % hz, _pass(Vector3(10.0, 0.0, 0.0), delta, always), 0.0)
		var steady := _pass(Vector3(16.0, 0.0, 0.0), delta, false)
		var fast := _pass(Vector3(40.0, 0.0, 0.0), delta, false)
		var _ok4 := t.check("%d Hz: a swing cuts, a fast one deeper" % hz, steady >= 1.0 and fast > steady and fast <= HotWire.DEEP, "%.2f %.2f" % [steady, fast])
		_once_a_pass(hz)
	var wire := HotWire.new()
	var lit: Array[bool] = []
	for speed: float in [0.0, 13.0, 15.0, 12.0, 9.0, 13.0, 4000.0]:
		wire.follow(Vector3.ZERO, HOOK, 0.01)
		wire.follow(Vector3(speed * 0.01, 0.0, 0.0), HOOK, 0.01)
		lit.append(wire.lit())
	var _shown := t.eq("the line lights at speed, does not flicker, and a ball set down elsewhere is no swing", lit, [false, false, true, true, false, false, false] as Array[bool])
	wire.follow(Vector3.ZERO, HOOK, 0.01)
	wire.follow(Vector3(40.0, 0.0, 0.0), HOOK, 0.01)
	var _jumped := t.eq("a ball set down elsewhere cuts nothing on the way", wire.cut(self, HALF_WAY, 0.5, REACH), 0.0)


# The depth of the first cut half way along the line while its ball end moves like this.
func _pass(moves: Vector3, delta: float, always: bool) -> float:
	var wire := HotWire.new()
	wire.follow(Vector3(0.0, 1.0, 0.0), HOOK, delta)
	wire.follow(Vector3(0.0, 1.0, 0.0) + moves * delta, HOOK, delta)
	return 1.0 if always else wire.cut(self, HALF_WAY, 0.5, REACH)


func _once_a_pass(hz: int) -> void:
	var wire := HotWire.new()
	var cuts := 0
	var side := 0.0
	for i in roundi(hz * 3.75):
		var turn := TAU * float(i) / hz
		var ball := Vector3(6.0 * sin(turn), 1.0, 0.0)
		wire.follow(ball, HOOK, 1.0 / hz)
		side = absf(ball.x * 0.5)
		if wire.cut(self, HALF_WAY, maxf(side - 0.5, 0.0), 0.6) > 0.0:
			cuts += 1
	var _ok6 := t.eq("%d Hz: four swings to and fro are eight cuts" % hz, cuts, 8)


func _real() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	var ball: PlayerBall = game.player
	ball.source = Intent.Scripted.new()
	var flow: Object = game.flow
	flow.call("press_start")
	flow.call("choose_class", 0)
	for _i in 6:
		await physics_frame
	var combat: Combat = game.ctx.spawner
	var run: Object = game.run
	var parts: Array = run.get("parts")
	parts.assign(["grapple_mut:hot_wire"])
	var build: Object = game.ctx.build
	var effects: Object = build.get("effects")
	effects.call("refresh", parts)
	var at := ball.ball_position()
	var hook := at + Vector3(0.0, 1.0, -20.0)
	var row: Array[Node3D] = []
	for i in 3:
		row.append(combat.spawn_enemy("chaser", at + Vector3(4.0 + 4.0 * i, 0.0, -9.0)))
	var held: Node3D = combat.spawn_enemy("chaser", hook)
	for one: Node3D in row + ([held] as Array[Node3D]):
		one.set("hp", 500.0)
	await physics_frame
	if not T.plant_active("--plant-no-swing"):
		ball.reset_to(at, Vector3(24.0, 0.0, 0.0))
	Augments.attach(ball.kit, at, hook, Vector3.BACK, held)
	for _i in 90:
		if is_instance_valid(held):
			held.global_position += Vector3(0.12, 0.0, 0.0)
			ball.kit.anchor = held.global_position
		await physics_frame
	var lost := row.map(func(one: Node3D) -> float: return 500.0 - float(one.get("hp")) if is_instance_valid(one) else 500.0)
	var _swung := t.check("one swing cuts three machines under the line", float(lost.min()) >= 48.0, str(lost))
	var _hangs := t.eq("the machine the line hangs on takes no cut", float(held.get("hp")), 500.0)
	game.free()
