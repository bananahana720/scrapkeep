extends SceneTree

# PLANT --plant-stiff-streamers -> [60 Hz tips dip on launch and curl back up on the dive]

const T := preload("res://tests/support/t.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const CinderHeat := preload("res://src/world/cinder_heat.gd")
const DustSquall := preload("res://src/world/dust_squall.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const DustRows := preload("res://src/core/dust_rows.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const RollTrack := preload("res://src/presentation/roll_track.gd")
const RollTrail := preload("res://src/presentation/roll_trail.gd")

var t := T.new("roll_motion_test")


class Ground extends RefCounted:
	var kind := "sand"
	var level := 0.0
	var points: Array[Vector3] = []
	var biome := 1
	var stage := 1
	var baked := ""
	var flood
	var title := ""

	func map() -> Dictionary:
		return {"title": title}

	func world() -> int:
		return biome

	func park_ground(_stage: int):
		return self

	func finish_at(_point: Vector3, fallback: String) -> String:
		return baked if baked != "" else fallback

	func material_at(point: Vector3) -> Dictionary:
		points.append(point)
		return {"material": kind, "surface_y": level}


class Basin extends RefCounted:
	func in_basin(_at: Vector3) -> bool:
		return true


class Rider extends RefCounted:
	var kit := {"slamming": false}
	var mass := 1.0

	func heft() -> float:
		return mass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_pace(hz)
		_slipstream(hz)
		_flanks(hz)
		_wake(hz)
		_movement(hz)
		_coat(hz)
	_surfaces()
	quit(t.verdict())


func _pace(hz: int) -> void:
	var label := "%d Hz " % hz
	var trail := RollTrail.new()
	var dt := 1.0 / hz
	var at := Vector3.ZERO
	var path: Array[Vector3] = []
	for i in hz:
		at += Vector3.FORWARD * (12.0 * dt)
		path = trail.sample(dt, at, 12.0, SpeedTier.CRUISE, 7.0)
	var climb := 0.0
	var broad := 0.0
	for i in hz:
		at += Vector3.FORWARD * (18.0 * dt)
		path = trail.sample(dt, at, 18.0, SpeedTier.FAST, 7.0)
		if i == roundi(0.10 * hz) - 1:
			climb = at.distance_to(path.back())
			broad = trail.width()
	var coast := at.distance_to(path.back())
	t.check(label + "boost stretches both ribbons before they settle", climb > coast + 1.4 and broad > trail.width() + 0.28)
	t.near(label + "ribbon length after a tenth of a second", climb, 4.23, 0.03)
	t.check(label + "a straight wake stays on the route", path.all(func(p): return is_zero_approx(p.x) and is_zero_approx(p.y) and p.z > at.z))
	at += Vector3.FORWARD * (10.0 * dt)
	path = trail.sample(dt, at, 10.0, SpeedTier.CRUISE, 7.0)
	t.check(label + "losing speed pulls in the tail", at.distance_to(path.back()) < coast * 0.5 and trail.width() < 0.75)
	for i in hz:
		at += Vector3.FORWARD * (21.0 * dt)
		path = trail.sample(dt, at, 21.0, SpeedTier.BLAZING, 3.0)
	t.check(label + "close chase still clears the lens", at.distance_to(path.back()) < 1.6)
	t.check(label + "a warp leaves no bridge", trail.sample(dt, at + Vector3.UP * 30.0, 21.0, SpeedTier.FAST, 7.0).is_empty())
	trail.clear()
	t.check(label + "a fresh take has no previous momentum", trail.sample(dt, at, 12.0, SpeedTier.CRUISE, 7.0).is_empty() and trail.width() < 1.0)


func _slipstream(hz: int) -> void:
	var label := "%d Hz " % hz
	var trail := RollTrail.new()
	var dt := 1.0 / hz
	var at := Vector3.ZERO
	var path: Array[Vector3] = []
	var wind := 0.0 if T.plant_active("--plant-stiff-streamers") else 1.0
	var sprint := 0.0
	for leg in [Vector3.FORWARD, Vector3(0.0, -0.8, -0.6)]:
		for i in roundi(0.5 * hz):
			at += leg * (18.0 * dt)
			path = trail.sample(dt, at, 18.0, SpeedTier.FAST, 7.0)
		sprint = at.distance_to(path[-1])
		for i in roundi(0.2 * hz):
			at += leg * (18.0 * dt)
			path = trail.sample(dt, at, 18.0, SpeedTier.FAST, 7.0, 0.0, wind)
		var bow := path[8] - path[0].lerp(path[-1], 8.0 / (path.size() - 1))
		var tail := path[-1] - at
		t.check(label + "wind stretches the wake without detaching its head", tail.length() > sprint + 0.78
			and path[0].distance_to(at - leg * RollTrail.START) < 0.001, str(tail))
		t.check(label + "tips dip on launch and curl back up on the dive",
			bow.y > 0.075 if leg == Vector3.FORWARD else bow.y < -0.15, str(bow))
	path = trail.sample(dt, at + Vector3.FORWARD * 18.0 * dt, 18.0, SpeedTier.FAST, 7.0)
	t.check(label + "touchdown draws in the flight arc", path[0].distance_to(path[-1]) < sprint)


func _framed(view: Transform3D, point: Vector3) -> Vector2:
	var local := view.inverse() * point
	return Vector2(local.x, local.y) / -local.z


func _flanks(hz: int) -> void:
	var label := "%d Hz " % hz
	var trail := RollTrail.new()
	var dt := 1.0 / hz
	var path: Array[Vector3] = []
	var at := Vector3.ZERO
	for i in hz:
		var turn := smoothstep(0.65, 1.0, i * dt)
		var velocity := Vector3(0.84 * turn, -0.30 * turn, -1.0).normalized() * 19.0
		at += velocity * dt
		path = trail.sample(dt, at, 19.0, SpeedTier.FAST, 7.0)
	var eye := at + Vector3(1.3, 3.2, 6.8)
	var view := Transform3D(Basis.looking_at(at + Vector3.LEFT * 2.0 - eye) * Basis(Vector3.BACK, 0.12), eye)
	var sides := trail.flanks(path, view, at)
	var start := _framed(view, path[0])
	var end := _framed(view, path[-1])
	var offset := _framed(view, path[0] + sides[0]) - start
	# Holding a metre of separation all the way to the lens should fail this turn.
	var planted := _framed(view, path[-1] + sides[0]) - end
	t.check(label + "the bank changes depth enough to expose a diverging pair", planted.distance_to(offset) > 0.02)
	var error := 0.0
	for i in path.size():
		var centre := _framed(view, path[i])
		for sign_side in [-1.0, 1.0]:
			var edge := _framed(view, path[i] + sides[i] * sign_side)
			error = maxf(error, edge.distance_to(centre + offset * sign_side))
	t.check(label + "both highlights bend and stretch with the projected track", error < 0.00001 and offset.length() > 0.10)


func _wake(hz: int) -> void:
	var label := "%d Hz " % hz
	var soil := Ground.new()
	var track := RollTrack.new()
	var response := RollResponse.new()
	response.setup({"terrain": soil})
	root.add_child(track)
	var state := BallState.new()
	state.grounded = true
	var dt := 1.0 / hz
	var at := Vector3.UP * Tuning.RADIUS
	var stride := Vector3.FORWARD * (18.0 * dt)
	var press := func(where: Vector3):
		response.step(dt, where, state)
		track.step(dt, response)
	for ground in [[1, "sand"], [1, "sandstone"], [1, "concrete"], [2, "sand"], [2, "stone"]]:
		soil.biome = ground[0]
		soil.kind = ground[1]
		var printed := false
		for i in hz:
			press.call(at)
			printed = printed or track.visible
			at += stride
		t.check(label + "world %d %s takes no print under the ball" % ground, not printed
			and track.multimesh.visible_instance_count == 0 and response.contact)
	track.clear()
	response.clear()
	soil.biome = 1
	soil.kind = "water"
	at = Vector3.UP * Tuning.RADIUS
	soil.points.clear()
	for i in hz:
		press.call(at)
		at += stride
	var pool := track.multimesh
	var used := pool.visible_instance_count
	if not t.check(label + "a continuous roll parts the water", track.visible and used >= 25):
		track.free()
		return
	var interval := ceilf(RollTrack.STEP / stride.length())
	t.eq(label + "contact strips follow distance, independent of the render rate", used, floori((hz - 1) / interval))
	t.check(label + "the sampled foot is on the ground", soil.points[0].is_zero_approx() and is_zero_approx(soil.points.back().y))
	response.sample_floor(at + Vector3.UP * 0.24, state)
	t.near(label + "the first landing pulse finds the floor before the mount settles", response.point.y, 0.0)
	state.grounded = false
	for i in roundi(0.2 * hz):
		at += stride
		press.call(at + Vector3.UP)
	t.eq(label + "a jump adds no wake", pool.visible_instance_count, used)
	state.grounded = true
	press.call(at)
	t.eq(label + "landing never bridges the jump", pool.visible_instance_count, used)
	for i in hz:
		at += stride
		press.call(at)
	t.eq(label + "long runs reuse the same pool", pool.visible_instance_count, pool.instance_count)
	soil.kind = "sand"
	for i in roundi(0.6 * hz):
		at += stride
		press.call(at)
	t.check(label + "the last ripple stays behind on leaving the water", track.visible)
	for i in roundi(0.2 * hz):
		at += stride
		press.call(at)
	t.check(label + "the tail fades on dry ground", not track.visible and pool.visible_instance_count == 0)
	soil.kind = "water"
	soil.level = -2.0
	for i in hz:
		at += stride
		press.call(at)
	t.check(label + "a raised deck leaves no wake on the water below", not track.visible)
	soil.level = 0.0
	press.call(at)
	press.call(at + Vector3.RIGHT * 20.0)
	t.check(label + "a warp leaves no strip of wake", not track.visible)
	press.call(at + Vector3.RIGHT * 21.0)
	t.check(label + "a new path restarts the wake", track.visible)
	soil.biome = 3
	soil.kind = "sand"
	press.call(at + Vector3.RIGHT * 22.0)
	t.eq(label + "a surface change does not drag a water wake into cloud", pool.visible_instance_count, 1)
	press.call(at + Vector3.RIGHT * 23.0)
	t.eq(label + "the first full stride in cloud parts it afresh", pool.visible_instance_count, 2)
	soil.biome = 1
	soil.kind = "water"
	track.clear()
	at = Vector3.UP * Tuning.RADIUS
	press.call(at)
	soil.level = 0.9
	press.call(at + Vector3.UP * soil.level)
	t.check(label + "vertical displacement alone never draws a wake", not track.visible)
	track.clear()
	t.check(label + "clearing the run clears all tracks", not track.visible and pool.visible_instance_count == 0)
	var fx := WorldFx.install(root, 1)
	soil.kind = "sandstone"
	soil.level = 0.0
	fx.steer_wake(at, 0.12, Vector3.ZERO, true)
	press.call(at)
	press.call(at + Vector3.FORWARD)
	t.check(label + "the wash colours the shell without printing over the foam", response.kind == RollResponse.WATER
		and response.contact and not track.visible and is_equal_approx(response.point.y, 0.12))
	fx.steer_wake(at, NAN, Vector3.ZERO)
	press.call(at + Vector3.FORWARD * 2.0)
	t.check(label + "the dry bank starts with a clean footprint", response.kind == RollResponse.SLICK and not track.visible)
	press.call(at + Vector3.FORWARD * 3.0)
	t.check(label + "the next dry stride takes no print either", not track.visible)
	fx.free()
	track.free()


func _movement(hz: int) -> void:
	var label := "%d Hz " % hz
	var events := GameEvents.new()
	var player := Rider.new()
	var state := BallState.new()
	var response := RollResponse.new()
	var run := {"parts": ["starter"], "panels": []}
	response.setup({"events": events, "player": player, "run": run})
	var dt := 1.0 / hz
	state.grounded = true
	state.velocity = Vector3.FORWARD * 18.0
	events.boosted.emit(Vector3.FORWARD)
	for frame in roundi(0.10 * hz):
		response.step(dt, Vector3.UP, state)
	t.near(label + "boost opens the shoulder then fades in real time", response.boost, 2.0 / 3.0, 0.001)
	state.carving = true
	player.mass = 3.2
	run.panels.append("plate")
	for frame in roundi(0.30 * hz):
		response.step(dt, Vector3.UP, state)
	t.check(label + "drift fans the wake after the boost settles", response.drift == 1.0 and response.boost == 0.0)
	t.check(label + "mass and fitted hardware reach the shell independently", response.weight > 0.99 and response.gear == 2)
	state.carving = false
	state.grounded = false
	state.velocity = Vector3.UP * 20.0
	events.vault_kicked.emit(Vector3.UP, 20.0)
	for frame in roundi(0.20 * hz):
		response.step(dt, Vector3.UP, state)
	t.near(label + "a vault keeps its vertical speed", response.speed(state), 20.0, 0.001)
	t.near(label + "air clears drift but keeps the vault pulse", response.vault, 1.0 - 0.20 / RollResponse.VAULT_S, 0.001)
	t.eq(label + "no drift in air", response.drift, 0.0)
	t.near(label + "a sustained flight picks up the wind", response.wind, 0.90, 0.001)
	t.near(label + "the glint follows air distance", response.wind_phase, 4.0 * 0.068, 0.001)
	player.kit.slamming = true
	state.velocity = Vector3.DOWN * 23.0
	response.step(dt, Vector3.UP, state)
	t.check(label + "the plunge still has speed on a vertical drop", response.diving and response.speed(state) == 23.0)
	state.grounded = true
	events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	for frame in roundi(0.10 * hz):
		response.step(dt, Vector3.UP, state)
	t.check(label + "the impact ends both airborne effects", not response.diving and response.vault == 0.0)
	t.near(label + "slam settles on the ground clock", response.slam, 1.0 - 0.1 / RollResponse.SLAM_S, 0.001)
	t.eq(label + "all effects leave velocity alone", state.velocity, Vector3.DOWN * 23.0)
	t.near(label + "a loaded landing holds the edge light", response.compression, 1.0 - 0.10 / 0.24, 0.001)
	for frame in roundi(0.20 * hz):
		response.step(dt, Vector3.UP, state)
	t.check(label + "pressure and wind settle after a slam", response.compression == 0.0 and response.wind == 0.0)
	player.mass = 1.0
	events.landed.emit(3.0)
	t.eq(label + "small ground chatter never lights the rim", response.compression, 0.0)
	events.landed.emit(20.0)
	for frame in roundi(0.10 * hz):
		response.step(dt, Vector3.UP, state)
	t.near(label + "the unladen shell rebounds sooner", response.compression, 1.0 - 0.10 / 0.16, 0.001)
	response.clear()
	t.check(label + "a restart clears compression and the wind clock", response.compression == 0.0 and response.wind_phase == 0.0)
	t.check(label + "a new run starts cold", response.slam == 0.0 and response.weight == 0.0 and response.gear == 0)
	events.free()


func _coat(hz: int) -> void:
	var label := "%d Hz " % hz
	var response := RollResponse.new()
	var soil := Ground.new()
	response.setup({"terrain": soil})
	var state := BallState.new()
	state.grounded = true
	var dt := 1.0 / hz
	soil.kind = "water"
	response.step(dt, Vector3.UP, state)
	var wet: Color = RollResponse.GLASS[RollResponse.WATER]
	t.eq(label + "the starting material is immediate", response.enamel(), wet)
	soil.kind = "sandstone"
	soil.biome = 2
	soil.baked = "slag"
	for frame in roundi(0.10 * hz):
		response.step(dt, Vector3.UP, state)
	var hot: Color = RollResponse.GLASS[RollResponse.CINDER]
	var mix := wet.lerp(hot, 1.0 - exp(-1.3))
	t.check(label + "the glass warms after the first hot print", response.kind == RollResponse.CINDER and response.enamel().is_equal_approx(mix))
	soil.biome = 3
	soil.baked = "net"
	for frame in roundi(0.10 * hz):
		response.step(dt, Vector3.UP, state)
	var cool: Color = RollResponse.GLASS[RollResponse.CLOUD]
	t.check(label + "a rapid change cools from the current reflection", response.kind == RollResponse.CLOUD
		and response.enamel().is_equal_approx(mix.lerp(cool, 1.0 - exp(-1.3))))
	response.clear()
	soil.baked = "basalt"
	response.step(dt, Vector3.UP, state)
	t.eq(label + "reset does not carry over the previous surface", response.enamel(), RollResponse.GLASS[RollResponse.BASALT])


func _surfaces() -> void:
	var soil := Ground.new()
	var heat := CinderHeat.new()
	var squall := DustSquall.new(Vector2.DOWN)
	var world := {"events": {"squall": squall}, "cinder_heat": heat}
	var response := RollResponse.new()
	response.setup({"terrain": soil, "root": {"world": world}})
	var state := BallState.new()
	state.grounded = true
	var dt := 1.0 / 90.0
	for sample in [[1, "sand", RollResponse.SAND], [1, "sandstone", RollResponse.SLICK],
			[1, "concrete", RollResponse.METAL], [2, "sand", RollResponse.TAILINGS],
			[2, "tailings", RollResponse.TAILINGS], [2, "basalt", RollResponse.BASALT],
			[3, "sandstone", RollResponse.CLOUD], [3, "net", RollResponse.CLOUD]]:
		soil.biome = sample[0]
		soil.baked = sample[1]
		response.step(dt, Vector3.UP, state)
		t.eq("world %d, baked %s" % [sample[0], sample[1]], response.kind, sample[2])
		if sample[2] == RollResponse.CLOUD:
			t.eq("a wake parts the cloud and never %s" % sample[1], response.imprint, sample[1] == "net")
	t.check("sky wisps follow the cloud bank", response.gust.x > 0.0)
	squall.begin(16.0)
	squall.step(5.0)
	response.step(dt, Vector3.UP, state)
	t.check("gust pushes the trail downwind", response.gust.z > 2.0)
	soil.biome = 2
	soil.baked = "basalt"
	heat.step_at(dt, true, 100.0, Vector3.UP)
	response.step(dt, Vector3.UP, state)
	t.eq("a live cinder bed overrides the rock", response.kind, RollResponse.CINDER)
	heat.reset()
	response.step(dt, Vector3.UP, state)
	t.eq("cooling returns to basalt", response.kind, RollResponse.BASALT)
	soil.title = "park_sinkhole"
	soil.level = -101.8
	var on_the_lake := Vector3(5, soil.level + 1.0, 165)
	response.step(dt, on_the_lake, state)
	t.eq("drops off the still lake have its own colour", response.spray_tone(), RollResponse.LAKE_SPRAY)
	state.grounded = false
	response.step(dt, on_the_lake + Vector3.UP * 0.4, state)
	t.eq("a hop off the lake keeps that colour", response.spray_tone(), RollResponse.LAKE_SPRAY)
	state.grounded = true
	response.step(dt, on_the_lake + Vector3.LEFT * 300.0, state)
	t.eq("dry rock has the colour of rock", response.spray_tone(), DustRows.of("park_sinkhole", "basalt", Vector2.ZERO))
	soil.title = ""
	soil.flood = Basin.new()
	soil.kind = "water"
	soil.level = 1.0
	state.grounded = false
	response.step(dt, Vector3.UP * 1.75, state)
	t.check("a skim throws spray at the waterline", response.kind == RollResponse.WATER and response.imprint and is_equal_approx(response.point.y, 1.0))
	response.step(dt, Vector3.UP * 2.75, state)
	t.check("no spray across an open gap", not response.contact and not response.imprint)
	state.grounded = true
	response.step(dt, Vector3.DOWN, state)
	t.check("a submerged shell cannot scratch the water surface", response.kind == RollResponse.WATER and not response.contact and not response.imprint)
