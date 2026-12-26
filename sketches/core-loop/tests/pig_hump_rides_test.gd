# smoke: solo timeout=300s (560 rides across the side edges of the Dam's launch hump, at three clocks)
extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const PigRun := preload("res://src/world/pig_run.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# A ball that comes aslant over a side edge of the hump goes over it or past it. Nothing inside the solid catches it.
# Only a few millimetres decide whether a ball meets a seam, so the rides stand in rows 0.1 m apart.

const CLOCKS := [60, 90, 120]
const SPEEDS := [30.0, 50.0]
const ANGLES := [-20.0, -12.0]
const LANES := 20
const FIRST_LANE_M := 4.4
const LANE_STEP_M := 0.1
## Where a ride starts, back along its way from the edge it aims at.
const RUN_UP_M := 10.0
const RIDE_S := 0.75
## How much of its speed along the canal a ball keeps in the hardest single step beside or on the hump. The side is a wall and
## a blow on it leaves 0.6; an upright face inside leaves 0.1.
const KEEPS := 0.45
## Further out than this across, the ball meets the canal's own bank.
const NEAR_M := 8.0
const PLANT_CLOCK := 90

var _t := T.new("pig_hump_rides_test")
var _continued: Continued
var _hump: PigRun


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_continued = Continued.new(self, "pig_hump_rides")
	_continued.table = "park"
	await _continued.start(1, 0)
	var game = _continued.game
	game.ctx.calm = true
	var maps: Array = game.ctx.terrain.maps
	for i in maps.size():
		if i > 0 and "map" in maps[i] and String(maps[i].map).contains("dam"):
			game.flow.enter_stage(i + 1, Vector3(0, 0, 14), false)
			await _continued.built()
	for i in 30:
		await physics_frame
	if game.run.start_pick_pending():
		game.run.take_start_pick(0)
	for machine in get_nodes_in_group("enemy"):
		machine.queue_free()
	_hump = get_first_node_in_group(PigRun.HUMP_GROUP)
	for clock: int in CLOCKS:
		for down: bool in [true, false]:
			var least := await _ride_all(clock, down)
			_t.check("%d Hz: no ball is caught on its way %s the canal" % [clock, "down" if down else "up"], least.kept >= KEEPS, "%s" % least)
	_plant_faces()
	var caught := await _ride_all(PLANT_CLOCK, true)
	_t.check("planted: blocks side by side catch one on their inner faces", caught.kept < KEEPS, "%s" % caught)
	quit(_t.verdict())


## The ride with the hardest step, out of all of them. `down`: with the water, up the ramp.
func _ride_all(clock: int, down: bool) -> Dictionary:
	Engine.physics_ticks_per_second = clock
	var least := {"kept": INF, "ride": ""}
	for speed: float in SPEEDS:
		for angle: float in ANGLES:
			for i in LANES:
				var lane := FIRST_LANE_M + LANE_STEP_M * i
				var kept := await _ride(clock, speed, angle, lane, down)
				if kept < least.kept:
					least = {"kept": kept, "ride": "%.0f m/s, %.0f degrees, lane %.1f" % [speed, angle, lane]}
	return least


func _ride(clock: int, speed: float, angle: float, lane: float, down: bool) -> float:
	var game = _continued.game
	var turn := deg_to_rad(angle)
	var hump := _hump.rack_place()
	var way := Vector3(sin(turn), 0.0, cos(turn))
	var from := Vector3(lane - tan(turn) * 3.0, 0.0, 0.0) - way * RUN_UP_M
	if not down:
		way.z = -way.z
		from.z = PigRun.HUMP[4][0] + PigRun.HUMP[5][0] - from.z
	way = hump.basis * way
	from = hump * from
	from.y = game.ctx.terrain.height(from.x, from.z)
	way.y = game.ctx.terrain.height(from.x + way.x, from.z + way.z) - from.y
	from.y += Tuning.RADIUS + 0.02
	game.run.hp = game.run.max_hp
	game.player.reset_to(from, way.normalized() * speed)
	var along := hump.basis.z * (1.0 if down else -1.0)
	var before := 0.0
	var kept := 1.0
	for i in roundi(RIDE_S * clock):
		await physics_frame
		var now: float = game.player.state.velocity.dot(along)
		var at: Vector3 = hump.affine_inverse() * game.player.ball_position()
		if before > 0.0 and absf(at.x) < NEAR_M:
			kept = minf(kept, now / before)
		before = now
		if at.x < 0.0 or (at.z > PigRun.HUMP[-1][0] if down else at.z < PigRun.HUMP[0][0]):
			break
	return kept


# The solid as it was: a block for each stretch, each with upright ends.
func _plant_faces() -> void:
	var body := _hump.get_node("Hump")
	for shape in body.get_children():
		shape.free()
	for i in PigRun.HUMP.size() - 1:
		body.add_child(PigRun.block([PigRun.HUMP[i], PigRun.HUMP[i + 1]]))
