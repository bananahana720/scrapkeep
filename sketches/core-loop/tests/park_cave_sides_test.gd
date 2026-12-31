# smoke: fixed-fps=60 timeout=300s (a real ball is rolled 32 times)
extends SceneTree

# The hole a cave-in leaves has sides: a real ball rolls across the lid while it sinks and across the floor afterwards,
# on eight bearings at two speeds and two physics rates, and is followed until it is out. It is never under the ground,
# never stopped dead, and no single tick takes more than a quarter of its speed. Nobody steers until it has met the
# side ahead. Then the player pushes on, and it gets out. The solid bank has no notch to pinch a
# ball, and the drawn rock stays by it.
# PLANT --plant-open -> [across east at 15, 60 Hz: never under the ground], [floor east at 28, 60 Hz: gets out]: the hole has no sides
# PLANT --plant-loose -> [loose on the lid, lid down 2.5 m]: what lies on the lid does not know that it does
# Planted by hand: lower_roof that moves the shapes of the lid -> [it sinks as one body, no shape moves within one]
# Headless draws nothing: look at the sides in a drawn run.

const Terrain := preload("res://src/world/terrain.gd")
const EventGround := preload("res://src/world/events/event_ground.gd")
const CaveSides := preload("res://src/world/events/cave_sides.gd")
const Scatter := preload("res://src/world/scatter.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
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
const SPEEDS := [15.0, 28.0]
const BEARINGS := {"west": Vector2(-1, 0), "east": Vector2(1, 0), "north": Vector2(0, -1), "south": Vector2(0, 1),
		"north-west": Vector2(-1, -1), "north-east": Vector2(1, -1), "south-west": Vector2(-1, 1), "south-east": Vector2(1, 1)}
const FOLLOW_S := 8.0
const GAP_M := 0.3
const NOTCH_DEG := 25.0
const CENTRE := Vector2(-262.0, -520.0)
const HALF := Vector2(16.0, 20.0)

@warning_ignore("unsafe_cast")
var t := T.new((get_script() as Script).resource_path.get_file().get_basename())
var w: World
var roof: Dictionary
var ball: PlayerBall
var push := Intent.Scripted.new()
var tuning := Tuning.new()


func _initialize() -> void:
	_run.call_deferred()


# park_cave_sides_120_test.gd rolls at the other rate.
func _rates() -> Array:
	return [60]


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
	var stood := _places_in_bodies()
	EventGround.lower_roof(roof, 0.01)
	t.check("once the lid starts down they are", not shape.disabled)
	# A shape moved within its body has the engine build that body anew: 320 times a step it left 5 pictures a second.
	@warning_ignore("return_value_discarded")
	t.check("it sinks as one body, no shape moves within one", not stood.is_empty() and stood == _places_in_bodies(), "%d shapes" % stood.size())
	EventGround.lower_roof(roof, 0.0)

	_loose_things()

	var events := GameEvents.new()
	w.add_child(events)
	ball = PlayerBall.new()
	w.add_child(ball)
	ball.source = push
	ball.setup(tuning, events, Vector3(CENTRE.x, _ground(CENTRE) + 5.0, CENTRE.y))
	_rock(sides)
	var ramp: Vector2 = Vector2(sides.get_meta("ramp"))
	var rate := Engine.physics_ticks_per_second
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for bearing: String in BEARINGS:
			var way: Vector2 = (BEARINGS[bearing] as Vector2).normalized()
			# From three metres inside the far edge, behind the middle.
			var reach := minf(HALF.x / maxf(absf(way.x), 0.001), HALF.y / maxf(absf(way.y), 0.001)) - 3.0
			for speed: float in SPEEDS:
				var label := "%s at %d, %d Hz" % [bearing, int(speed), hz]
				var across := await _trial("across " + label, CENTRE - way * reach, way * speed, true)
				var floored := await _trial("floor " + label, CENTRE - way * reach * 0.4, way * speed, false)
				for trial: Dictionary in [across, floored]:
					t.check("%s: never under the ground" % trial.label, trial.under == 0, str(trial))
					t.check("%s: never stopped dead" % trial.label, trial.slowest > speed * 0.3, str(trial))
					t.check("%s: no tick takes a quarter of the speed" % trial.label, trial.worst <= 0.25, str(trial))
					t.check("%s: gets out" % trial.label, trial.out, str(trial))
				if way == ramp:
					t.check("%s: the ramp lets it out without a jump" % floored.label, floored.left, str(floored))
	Engine.physics_ticks_per_second = rate
	ball.free()
	w.free()
	quit(t.verdict())


# What lies on the lid goes down with it and comes back with it; what lies beside the hole stays.
func _places_in_bodies() -> Array:
	var body: Node = roof.body
	return body.find_children("*", "CollisionShape3D", true, false).map(func(shape: CollisionShape3D) -> Vector3: return shape.position)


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


# The drawn rock by the solid bank, and no two faces of the bank turned in on each other sharply enough to hold a ball.
func _rock(sides: StaticBody3D) -> void:
	var drawn: PackedVector3Array = (sides.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var holder := sides.get_child(1) as CollisionShape3D
	var solid: PackedVector3Array = (holder.shape as ConcavePolygonShape3D).get_faces()
	var apart := 0.0
	var edges := {}
	var sharpest := 0.0
	var same := drawn.size() == solid.size()
	for k in range(0, solid.size(), 3):
		var tri := [solid[k] + holder.position, solid[k + 1] + holder.position, solid[k + 2] + holder.position]
		var normal: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
		var centre: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
		for n in 3:
			if same:
				apart = maxf(apart, drawn[k + n].distance_to(tri[n]))
			var a: Vector3 = tri[n]
			var b: Vector3 = tri[(n + 1) % 3]
			# Below the floor no ball reaches the bank.
			if minf(a.y, b.y) < _ground(Vector2(a.x, a.z)) - DEPTH_M + 0.05:
				continue
			var ends := [Vector3i((a * 100.0).round()), Vector3i((b * 100.0).round())]
			ends.sort()
			if edges.has(ends):
				var other: Array = edges[ends]
				if (centre - other[1]).dot(other[0]) > 0.001:
					sharpest = maxf(sharpest, rad_to_deg((other[0] as Vector3).angle_to(normal)))
			else:
				edges[ends] = [normal, centre]
	t.check("the drawn rock is within %.1f m of the solid bank" % GAP_M, same and apart <= GAP_M, "%.2f m, %d and %d corners" % [apart, drawn.size(), solid.size()])
	t.check("no inward notch in the solid bank", sharpest <= NOTCH_DEG, "%.0f degrees" % sharpest)
	print("ROCK apart %.2f m, sharpest inward fold %.1f degrees, %d triangles" % [apart, sharpest, solid.size() / 3])


# A ball followed until it is out. After a second and a half the player pushes on, the way it was sent. `slowest` is its
# least speed before that, while it meets the side ahead; `worst` is the largest share of its speed one tick took;
# `under` counts the ticks it spent below the ground.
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
	var gone := false
	var worst := 0.0
	var before := velocity.length()
	push.hold = {}
	for tick in int(hz * FOLLOW_S):
		if tick == hz * 3 / 2 and velocity != Vector2.ZERO:
			ball.drive_basis = Basis.looking_at(Vector3(velocity.x, 0.0, velocity.y))
			push.hold = {"move": Vector2(0.0, 1.0)}
		if sinking:
			EventGround.lower_roof(roof, DEPTH_M * clampf(float(tick) / hz / FILL_S, 0.0, 1.0))
		await physics_frame
		var at := ball.shown_position()
		var flat := Vector2(at.x, at.z)
		var above := at.y - _ground(flat)
		lowest = minf(lowest, above)
		if above < 0.0:
			under += 1
		var now := (ball.body().linear_velocity as Vector3).length()
		if tick < hz * 3 / 2:
			slowest = minf(slowest, now)
		# The first ticks settle the ball where it was put.
		if tick > 2 and before > 5.0:
			worst = maxf(worst, 1.0 - now / before)
		before = now
		var off := (flat - CENTRE).abs()
		if (off.x > HALF.x + 1.0 or off.y > HALF.y + 1.0) and above > 0.0 and at.y > _ground(flat):
			left = left or (flat - CENTRE).dot(velocity) > 0.0
			gone = true
			if tick >= hz * 3 / 2:
				break
	var end := ball.shown_position()
	var found := {"label": label, "slowest": snappedf(slowest, 0.1), "lowest": snappedf(lowest, 0.01), "under": under,
			"left": left, "out": gone, "worst": snappedf(worst, 0.01), "end": Vector3i(end.round()),
			"speed_end": snappedf((ball.body().linear_velocity as Vector3).length(), 0.1)}
	print("BALL %-34s before %4.1f after %5.1f slowest %5.1f worst tick %3.0f %% under %3d out %s left %s" % [label, velocity.length(),
			found.speed_end, found.slowest, found.worst * 100.0, under, gone, left])
	return found
