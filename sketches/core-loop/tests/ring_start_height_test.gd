extends SceneTree
# guards: src/core/flow.gd ball_is_low _place_beacon physics_step
# guards: src/core/beacon.gd low_enough
# guards: src/combat/pit_fight.gd _arrived step

# A Warden's fight starts with a ball that comes down into its ring, not with one that passes far overhead. In all
# six parks, with the Warden standing: a ball that flies over the ring and lands outside leaves the fight unstarted
# for good, a falling one starts it as soon as it is low enough, and a rolling one at the ring's edge as ever.
# A Warden that hangs higher than that is still woken by a ball that rams it up there.
# PLANT --plant-tall -> [stage 2: a ball far overhead passes the ring by]: no height is too high
# PLANT --plant-miss -> [stage 5: a ball that rams the Warden in the air starts the fight], [stage 6: a ball that rams the Warden in the air starts the fight]: the ball flies past what it should ram
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Beacon := preload("res://src/core/beacon.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const T := preload("res://tests/support/t.gd")

const RATES := {1: 60, 2: 90, 3: 120, 4: 60, 5: 90, 6: 120}
const OVERHEAD_M := 5.0
const ACROSS_MPS := 70.0
const OUTSIDE_M := 60.0
const RUN_UP_M := 14.0

var t := T.new("ring_start_height_test")
var g
var high_m := 0.0
var rammed := 0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.flow.force_warden = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	for stage: int in RATES:
		Engine.physics_ticks_per_second = RATES[stage]
		await _over("stage %d" % stage, stage)
		await _falls("stage %d" % stage, stage)
		await _rolls("stage %d" % stage, stage)
		await _rams("stage %d" % stage, stage)
	t.check("at least one Warden hangs high enough to be rammed in the air", rammed > 0)
	g.free()
	quit(t.verdict())


# Straight in front of the Warden, so a Warden that wants to be looked at is.
func _enter(stage: int) -> void:
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	await physics_frame
	high_m = g.flow.beacon.start_high_m
	if T.plant_active("--plant-tall"):
		g.flow.beacon.start_high_m = INF


func _idle() -> bool:
	return not g.flow.engaged() and g.flow.beacon.phase == Beacon.IDLE


func _look_at_warden(from: Vector3) -> void:
	g.camera.snap(((g.flow.warden.global_position - from) * Vector3(1, 0, 1)).normalized())


func _over(what: String, stage: int) -> void:
	await _enter(stage)
	var ring = g.flow.beacon
	t.check("%s: the Warden stands and the park sets a height" % what, g.flow.sealed and is_finite(high_m) and high_m > 0.0, str(high_m))
	# Carried straight across, so that it passes a wide ring as high as a narrow one: a little too high over the highest
	# ground on its way, and half a radius to the side the Warden does not stand on, because a hit on it starts the fight.
	var side := -1.0 if g.flow.warden.global_position.x > ring.global_position.x else 1.0
	var from: Vector3 = ring.global_position + Vector3(side * ring.radius * 0.5, 0, -ring.radius - 10.0)
	for i in int(ring.radius * 2.0):
		from.y = maxf(from.y, g.world.terrain.height(from.x, ring.global_position.z - ring.radius + i))
	from.y += high_m + OVERHEAD_M
	_look_at_warden(from)
	var crossed := false
	var lowest := INF
	var at := from
	while at.z < ring.global_position.z + ring.radius + 10.0:
		g.player.reset_to(at, Vector3(0, 0, ACROSS_MPS))
		await physics_frame
		var ball: Vector3 = g.player.ball_position()
		if ring.in_ring(ball):
			crossed = true
			lowest = minf(lowest, ball.y - maxf(ring.global_position.y, g.world.terrain.height(ball.x, ball.z)))
		at.z += ACROSS_MPS / Engine.physics_ticks_per_second
	t.check("%s: a ball far overhead passes the ring by" % what, crossed and lowest > high_m and _idle(), "%.0f m at its lowest" % lowest)
	var out: Vector3 = ring.global_position - Vector3(0, 0, ring.radius + OUTSIDE_M)
	g.player.reset_to(g.world.terrain.drop_point(out.x, out.z, 1.0))
	_look_at_warden(out)
	for k in 20:
		await physics_frame
	t.check("%s: and coming down outside starts nothing" % what, ring.phase == Beacon.IDLE, str(ring.phase))


func _falls(what: String, stage: int) -> void:
	await _enter(stage)
	var ring = g.flow.beacon
	# The Dam's Warden waits longer than the ring does: for a ball down on its yard.
	var low_m := minf(high_m, Dam.YARD_LOW) if g.flow.warden.get_meta("head", "") == "dam" else high_m
	var from: Vector3 = g.world.terrain.drop_point(ring.global_position.x, ring.global_position.z - ring.radius * 0.5, 1.0)
	from.y = maxf(from.y, ring.global_position.y) + high_m + 12.0
	g.player.reset_to(from)
	_look_at_warden(from)
	var started_at := INF
	for i in Engine.physics_ticks_per_second * 5:
		await physics_frame
		if ring.phase != Beacon.IDLE and started_at == INF:
			var at: Vector3 = g.player.ball_position()
			started_at = at.y - maxf(g.world.terrain.height(at.x, at.z), ring.global_position.y)
		if g.flow.engaged():
			break
	t.check("%s: a falling ball arrives when it is low enough" % what, started_at <= low_m and started_at > low_m - 3.0, "%.1f of %.1f m" % [started_at, low_m])
	t.check("%s: and the fight is on" % what, g.flow.engaged())


func _rolls(what: String, stage: int) -> void:
	await _enter(stage)
	var ring = g.flow.beacon
	var from: Vector3 = g.world.terrain.drop_point(ring.global_position.x, ring.global_position.z - ring.radius + 2.0, 1.0)
	g.player.reset_to(from, Vector3(0, 0, 8))
	_look_at_warden(from)
	for i in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if g.flow.engaged():
			break
	t.check("%s: a ball on the ground in the ring starts it as ever" % what, g.flow.engaged())


# What a ball in the air can ram: the Warden, and in the Islands one of the ropes, for he hangs out of reach until they
# are cut.
func _rams_at() -> Vector3:
	if g.flow.warden.mounting == "under_island":
		return Islands.slice_at(1, g.world.terrain.height(Islands.FEET[1].x, Islands.FEET[1].z) + high_m + 8.0)
	return g.flow.warden.global_position


func _rams(what: String, stage: int) -> void:
	await _enter(stage)
	var ring = g.flow.beacon
	var at := _rams_at()
	if at.y - maxf(g.world.terrain.height(at.x, at.z), ring.global_position.y) <= high_m + 2.0:
		return
	rammed += 1
	var from := at + Vector3(ring.radius * 0.5 if T.plant_active("--plant-miss") else 0.0, 0, -RUN_UP_M)
	g.player.reset_to(from, Vector3(0, 0, ACROSS_MPS))
	_look_at_warden(from)
	var lowest := INF
	for i in int(Engine.physics_ticks_per_second * RUN_UP_M * 2.0 / ACROSS_MPS):
		await physics_frame
		var ball: Vector3 = g.player.ball_position()
		lowest = minf(lowest, ball.y - maxf(ring.global_position.y, g.world.terrain.height(ball.x, ball.z)))
		if g.flow.engaged():
			break
	t.check("%s: a ball that rams the Warden in the air starts the fight" % what, g.flow.engaged() and lowest > high_m, "%.0f m over the ground" % lowest)
