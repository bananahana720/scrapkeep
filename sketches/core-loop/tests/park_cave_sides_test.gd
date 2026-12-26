extends SceneTree

# The hole a cave-in leaves has sides: a real ball rolls across the lid while it sinks, into the hole and out of its
# floor, at two speeds and on all four bearings, and is never under the ground and never stopped dead. It rolls out by
# the long ramp without a jump.
# PLANT --plant-open -> [across east at 14: never under the ground], [into east at 28: never under the ground]: the hole has no sides
# PLANT --plant-loose -> [loose on the lid, lid down 2.5 m]: what lies on the lid does not know that it does
# Headless draws nothing: look at the sides in a drawn run.

const Terrain := preload("res://src/world/terrain.gd")
const EventGround := preload("res://src/world/events/event_ground.gd")
const CaveSides := preload("res://src/world/events/cave_sides.gd")
const Scatter := preload("res://src/world/scatter.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

class Table:
	const DEFS := [{"map": "park_sinkhole", "stage": 1, "world": 1}]

class Context:
	extends RefCounted
	var root

class World:
	extends Node3D
	var terrain
	var ctx := Context.new()
	var events
	var presentation = null

const ID := "west_roof_cave_in"
const DEPTH_M := 2.5
const FILL_S := 3.0
const SPEEDS := [14.0, 28.0]
const BEARINGS := {"west": Vector2.LEFT, "east": Vector2.RIGHT, "north": Vector2.UP, "south": Vector2.DOWN}
const CENTRE := Vector2(-262.0, -520.0)
const HALF := Vector2(16.0, 20.0)

var t := T.new("park_cave_sides_test")
var w: World
var roof: Dictionary
var ball: PlayerBall
var tuning := Tuning.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	w = World.new()
	root.add_child(w)
	w.ctx.root = w
	var camera := Camera3D.new()
	w.add_child(camera)
	camera.position = Vector3(0, 200, 0)
	camera.current = true
	w.terrain = Terrain.new(Table)
	w.terrain.build(w)
	w.terrain.use(1)
	roof = w.terrain.cave_roof(ID)
	if "--plant-open" in OS.get_cmdline_user_args():
		_open_hole.call_deferred()
	var sides: StaticBody3D = roof.sides
	var shape := sides.get_child(1) as CollisionShape3D
	t.check("under the whole lid the sides are not solid", shape.disabled)
	EventGround.lower_roof(roof, 0.01)
	t.check("once the lid starts down they are", not shape.disabled)
	EventGround.lower_roof(roof, 0.0)

	_loose_things()

	var events := GameEvents.new()
	w.add_child(events)
	ball = PlayerBall.new()
	w.add_child(ball)
	ball.setup(tuning, events, Vector3(CENTRE.x, _ground(CENTRE) + 5.0, CENTRE.y))
	var ramp: Vector2 = Vector2(sides.get_meta("ramp"))
	for bearing: String in BEARINGS:
		var way: Vector2 = BEARINGS[bearing]
		var half := absf(way.dot(HALF))
		# Standing on the lid by the edge as it goes.
		var rest := await _trial("rest " + bearing, CENTRE + way * (half - 1.5), Vector2.ZERO, true)
		t.check("%s: never under the ground" % rest.label, rest.under == 0, str(rest))
		for speed: float in SPEEDS:
			var label := "%s at %d" % [bearing, int(speed)]
			# Across the lid while it sinks: from the far half, so that the side ahead is well down when the ball is there.
			var across := await _trial("across " + label, CENTRE - way * (half - 3.0), way * speed, true)
			var into := await _trial("into " + label, CENTRE - way * (half + 10.0), way * speed, false)
			var out := await _trial("floor " + label, CENTRE - way * (half * 0.4), way * speed, false)
			for trial: Dictionary in [across, into, out]:
				t.check("%s: never under the ground" % trial.label, trial.under == 0, str(trial))
				t.check("%s: never stopped dead" % trial.label, trial.slowest > speed * 0.3, str(trial))
			if way == ramp:
				t.check("%s: the ramp lets it out without a jump" % out.label, out.left, str(out))
	ball.free()
	w.free()
	quit(t.verdict())


# What lies on the lid goes down with it and comes back with it; what lies beside the hole stays.
func _loose_things() -> void:
	var places: Array[Vector2] = [CENTRE, CENTRE + Vector2(HALF.x + 3.0, 0.0)]
	var buffer := PackedFloat32Array()
	for at in places:
		buffer.append_array(PackedFloat32Array([1, 0, 0, at.x, 0, 1, 0, _ground(at), 0, 0, 1, at.y]))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.instance_count = places.size()
	batch.multimesh.buffer = buffer
	batch.set_meta("instance_buffer", buffer)
	if "--plant-loose" not in OS.get_cmdline_user_args():
		batch.add_to_group(Scatter.ON_GROUND)
	w.add_child(batch)
	# The lid has already started down once here, and found nothing.
	roof.erase("loose")
	for drop: float in [DEPTH_M, 0.0]:
		EventGround.lower_roof(roof, drop)
		var now: PackedFloat32Array = batch.get_meta("instance_buffer")
		t.near("loose on the lid, lid down %.1f m" % drop, buffer[7] - now[7], drop, 0.001)
		t.near("loose beside the hole, lid down %.1f m" % drop, buffer[19] - now[19], 0.0, 0.001)
	batch.free()
	roof.erase("loose")


func _ground(at: Vector2) -> float:
	return w.terrain.height(at.x, at.y)


# The sides stay in the tree for what reads them, and stop nothing.
func _open_hole() -> void:
	roof.sides.collision_layer = 0


# Three seconds of a ball that nobody steers. `slowest` is its least speed over the first second and a half, in which it
# meets the side ahead; `under` counts the ticks it spent below the ground.
func _trial(label: String, from: Vector2, velocity: Vector2, sinking: bool) -> Dictionary:
	EventGround.lower_roof(roof, 0.0 if sinking else DEPTH_M)
	await physics_frame
	await physics_frame
	var start := Vector3(from.x, _ground(from) + tuning.RADIUS + 0.05, from.y)
	ball.reset_to(start, Vector3(velocity.x, 0.0, velocity.y))
	var hz := Engine.physics_ticks_per_second
	var slowest := INF
	var lowest := INF
	var under := 0
	var left := false
	for tick in hz * 3:
		if sinking:
			EventGround.lower_roof(roof, DEPTH_M * clampf(float(tick) / hz / FILL_S, 0.0, 1.0))
		await physics_frame
		var at := ball.shown_position()
		var flat := Vector2(at.x, at.z)
		var above := at.y - _ground(flat)
		lowest = minf(lowest, above)
		if above < 0.0:
			under += 1
		if tick < hz * 3 / 2:
			slowest = minf(slowest, (ball.body().linear_velocity as Vector3).length())
		var off := (flat - CENTRE).abs()
		if (off.x > HALF.x + 1.0 or off.y > HALF.y + 1.0) and above > 0.0 and at.y > _ground(flat):
			left = left or (flat - CENTRE).dot(velocity) > 0.0
	var end := ball.shown_position()
	var found := {"label": label, "slowest": snappedf(slowest, 0.1), "lowest": snappedf(lowest, 0.01), "under": under,
			"left": left, "end": Vector3i(end.round()), "speed_end": snappedf((ball.body().linear_velocity as Vector3).length(), 0.1)}
	print("BALL %-18s slowest %5.1f lowest %7.2f under %3d left %s end %s speed %.1f" % [label, found.slowest, found.lowest, under, left, found.end, found.speed_end])
	return found
