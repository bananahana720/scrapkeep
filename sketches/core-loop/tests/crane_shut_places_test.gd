# smoke: solo timeout=360s
extends SceneTree

# The gate crane picks no tight place to come down: nothing within 12 m of a pier of the Dam's stoplog gate or of
# its standing wall, and nothing that reaches into the Flume's trough, mouth to end, ridden or not, with the box on
# its hook counted. Asked of the running game: a ball rolls past, and each place the crane would take is measured here against the gate's row and the trough's shape.
# Once the wall has burst, only the piers stay shut.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const SEED := 31
const OFF_M := 12.0
const SPEEDS := [15.0, 22.0, 30.0]
# Where the crane is when it looks, beside the gate on either side of it.
const CRANE_AT := [Vector2(150.0, 70.0), Vector2(106.0, 118.0), Vector2(128.0, 60.0)]

var _game
var _gate := {}
var _t := preload("res://tests/support/t.gd").new("crane_shut_places_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.ctx.calm = true
	for i in 4:
		await physics_frame
	_gate = ParkSchema.read_file("res://src/world/park/park_dam.json").data.stoplog_rows[0]
	await _by_the_gate()
	_after_the_burst()
	await _by_the_trough()
	_game.free()
	await physics_frame
	quit(_t.verdict())


# How far a place is from the nearest pier, or from the wall while it holds, on the flat.
func _off_gate(place: Vector3) -> float:
	var bays := int(_gate.bays)
	var end := bays * 0.5 * Stoplogs.BAY_M
	var x := place.x - float(_gate.at[0])
	return Vector2(x - clampf(x, -end, end), place.z - float(_gate.at[1])).length()


func _crane(x: float, z: float) -> Node3D:
	var rogue = _game.ctx.spawner.spawn_enemy("rogue_crane", _game.ctx.terrain.drop_point(x, z, 4.0))
	rogue.set_physics_process(false)
	rogue.meet(1)
	return rogue


func _by_the_gate() -> void:
	var middle := Vector3(float(_gate.at[0]), 0.0, float(_gate.at[1]))
	for speed: float in SPEEDS:
		var asked := 0
		var near := INF
		for at: Vector2 in CRANE_AT:
			var crane := _crane(at.x, at.y)
			for back: float in [60.0, 45.0, 30.0, 15.0, 0.0, -15.0]:
				_game.player.reset_to(_game.ctx.terrain.drop_point(middle.x, middle.z - back, 1.05), Vector3.BACK * speed)
				_game.camera.snap(Vector3.BACK)
				await physics_frame
				for spot: Vector3 in [crane.landing_spot(), crane.stand_ahead()]:
					if spot.is_finite():
						asked += 1
						near = minf(near, _off_gate(spot))
			crane.free()
		_t.check("%.0f m/s: (control) by the gate it finds places at all (%d)" % [speed, asked], asked > 0)
		_t.check("%.0f m/s: none of them is within %.0f m of the gate (nearest %.1f m)" % [speed, OFF_M, near], near >= OFF_M)


# Ten metres before the middle of a bay: by the wall while it holds, clear of both piers once it has gone.
func _after_the_burst() -> void:
	var gate = get_nodes_in_group("crane_shut_places").filter(func(node): return node is Stoplogs)[0]
	var middle := Vector3(float(_gate.at[0]), 0.0, float(_gate.at[1]))
	var before_bay := middle + Vector3(0.0, 0.0, -10.0)
	var by_pier := middle + Vector3(Stoplogs.BAY_M * 0.5, 0.0, -6.0)
	_t.check("(control) before the burst a bay's approach is shut", gate.shuts(before_bay, 2.4) and gate.shuts(by_pier, 2.4))
	gate.flood.release()
	_t.check("after the burst the same approach is open, by a pier it is not", not gate.shuts(before_bay, 2.4) and gate.shuts(by_pier, 2.4))


func _by_the_trough() -> void:
	# The Flume's trough is a place of the stage: a calm game leaves it out, so calm comes after it is built.
	_game.ctx.calm = false
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	var course = _game.world.activities.site("surge_run").course
	while not course.ready_to_ride():
		await physics_frame
	_game.ctx.calm = true
	var trough = course.trough
	var sites: Dictionary = ParkSchema.read_file("res://assets/park/park_flume/sites.json").data
	var home: Array = sites.rogue_places[0].at
	var own := _crane(float(home[0]), float(home[1]))
	var from_home: float = trough.room_inside(own.global_position) + own.reach_m()
	_t.check("trough: the crane's own place is clear of it (%.1f m)" % from_home, from_home <= 0.0)
	own.free()
	for ridden: bool in [true, false]:
		for speed: float in SPEEDS:
			var asked := 0
			var inside := -INF
			for on: float in [20.0, 40.0, 75.0, 130.0]:
				var d: float = trough.mouth_m + on
				var way: Vector3 = (trough.line.tangent(d) * Vector3(1.0, 0.0, 1.0)).normalized()
				var beside: Vector3 = trough.line.at(d) + way.cross(Vector3.UP) * 24.0
				var crane := _crane(beside.x, beside.z)
				if ridden:
					course.model.begin()
				for back: float in [45.0, 30.0, 15.0]:
					_game.player.reset_to(trough.line.at(d - back) + Vector3.UP * 1.05, way * speed)
					_game.camera.snap(way)
					await physics_frame
					for spot: Vector3 in [crane.landing_spot(), crane.stand_ahead()]:
						if spot.is_finite():
							asked += 1
							inside = maxf(inside, trough.room_inside(spot) + crane.reach_m())
				if ridden:
					course.model.ready_again()
				crane.free()
			var name := "trough %s, %.0f m/s: " % ["ridden" if ridden else "at rest", speed]
			_t.check(name + "(control) beside it it finds places at all (%d)" % asked, asked > 0)
			_t.check(name + "no part of it reaches in from any of them (%.1f m at most)" % inside, inside <= 0.0)
