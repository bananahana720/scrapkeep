extends SceneTree
# guards: src/world/contraptions.gd _show_air _build_thermal
# guards: src/world/dust_devil.gd _add
# smoke: fixed-fps=90

# Rising air carries a ball only so long (src/world/rising_air.gd), so nobody hangs in it for ever. With the
# thermal rows of the first four parks as they are, over a flat floor:
#   - a pilot who steers for the middle all the time still comes down, at 60, 90 and 120 ticks a second;
#   - they sink on their open sail, they do not drop;
#   - for the first UNTOUCHED_S neither lift nor look nor loudness changes, and the look goes before the lift;
#   - a ride that just goes up is as high as in air that never tires;
#   - what is heard and drawn at a column's foot falls with its air, and stands there once;
#   - leaving the air sets nothing back, touching ground does, and every column has its own clock.
# `TIRING` lines give each ride. Plants: --plant-tireless (the air never tires), --plant-forgetful (leaving it for
# a moment makes it fresh).

const T := preload("res://tests/support/t.gd")
const Augments := preload("res://src/movement/augments.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Events := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Player := preload("res://src/movement/player_ball.gd")
const RisingAir := preload("res://src/world/rising_air.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole"]
const RATES := [60, 90, 120]
const APART_M := 600.0
const START_M := 14.0
const FLOOR_M := 1.6
const DOWN_WITHIN_S := 25.0
const SAIL_SINK_MPS := 8.0
const ENDLESS_S := 1.0e6


class OneVent:
	extends RefCounted
	var title := "park_dam"
	var contraptions: Array = []


class Ride:
	extends RefCounted
	var id := ""
	var rig
	var ball
	var events
	var centre := Vector3.ZERO
	var steered := true
	var down_s := -1.0
	var top := 0.0
	var fastest_fall := 0.0
	var early_change := false
	var thin_s := -1.0
	var weak_s := -1.0
	var quiet_s := -1.0


var t := T.new("tiring_air_test")
var world: Node3D
var rows: Array = []


func _initialize() -> void:
	_clock()
	_run.call_deferred()


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	for park: String in PARKS:
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % park))
		rows.append_array((doc["contraption_rows"] as Array).filter(func(r: Dictionary) -> bool: return r["kind"] == "thermal"))
	t.eq("the first four parks have three columns", rows.size(), 3)
	_voice("park_pit", "dust_devil_floor")
	_voice("park_sinkhole", "cave_breath")
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for ride: Ride in await _fly_all(true, false):
			_judge(ride, "%s at %d a second " % [ride.id, rate])
	Engine.physics_ticks_per_second = 90
	var tiring := await _fly_all(false, false)
	var endless := await _fly_all(false, true)
	for i in tiring.size():
		t.near(tiring[i].id + ": a ride that just goes up is as high as ever", tiring[i].top, endless[i].top, 1.0)
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


# The effect of a park's own column, before and after its air is spent.
func _voice(park: String, id: String) -> void:
	var map := OneVent.new()
	map.title = park
	map.contraptions = rows.filter(func(row: Dictionary) -> bool: return row["id"] == id).map(
		func(row: Dictionary) -> Dictionary: return row.merged({"at": Vector2.ZERO}, true))
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.setup(map, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z), 14.0, 26.0)
	var effects := rig.get_children().filter(func(child: Node) -> bool: return child is Anchor)
	if t.eq(id + " has one effect at its foot", effects.size(), 1):
		var effect: Anchor = effects[0]
		var fresh := effect.level
		var air: RisingAir = rig.thermals[0]["air"]
		air.carry(RisingAir.CARRIES_S + RisingAir.FADE_S)
		var _facts := rig.step(0.1, Vector3(0.0, 500.0, 0.0), Vector3.ZERO, null, false)
		var _falls := t.eq(id + ": its effect falls with its air", [fresh, effect.level], [1.0, air.shown])
		var _spent := t.check(id + ": and the air is spent", air.shown < 0.5, "%.2f" % air.shown)
	rig.free()


func _judge(ride: Ride, at: String) -> void:
	print("TIRING %s%s" % [at, JSON.stringify({"top": snappedf(ride.top, 0.1), "down_s": snappedf(ride.down_s, 0.1), "thin_s": snappedf(ride.thin_s, 0.1),
		"quiet_s": snappedf(ride.quiet_s, 0.1), "weak_s": snappedf(ride.weak_s, 0.1), "fastest_fall": snappedf(ride.fastest_fall, 0.1)})])
	t.check(at + "comes down by itself", ride.down_s > 0.0 and ride.down_s <= DOWN_WITHIN_S, "%.1f s" % ride.down_s)
	t.check(at + "sinks on the sail", ride.fastest_fall < SAIL_SINK_MPS, "%.1f m/s" % ride.fastest_fall)
	t.check(at + "is as ever for the first %.0f s" % RisingAir.UNTOUCHED_S, not ride.early_change)
	t.check(at + "shows and sounds it before the lift goes", ride.thin_s > 0.0 and ride.quiet_s > 0.0 and ride.weak_s > 0.0
		and ride.quiet_s < ride.weak_s and ride.thin_s <= ride.weak_s - RisingAir.SIGN_S + 0.1, "thin %.1f, quiet %.1f, weak %.1f s" % [ride.thin_s, ride.quiet_s, ride.weak_s])


# One ball in each column at the same time. `endless` air never tires.
func _fly_all(steered: bool, endless: bool) -> Array:
	var rides: Array = []
	for i in rows.size():
		var ride := Ride.new()
		var row: Dictionary = rows[i].duplicate(true)
		ride.id = row["id"]
		ride.steered = steered
		ride.centre = Vector3(i * APART_M, 0.0, 0.0)
		row["at"] = Vector2(ride.centre.x, 0.0)
		var map := OneVent.new()
		map.contraptions = [row]
		ride.rig = Contraptions.new()
		world.add_child(ride.rig)
		ride.rig.setup(map, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z), 14.0, 26.0)
		if endless or T.plant_active("--plant-tireless"):
			ride.rig.thermals[0]["air"].carries_s = ENDLESS_S
		ride.events = Events.new()
		world.add_child(ride.events)
		ride.ball = Player.new()
		world.add_child(ride.ball)
		var from := ride.centre + Vector3.UP * START_M
		ride.ball.setup(Tuning.new(), ride.events, from)
		ride.ball.source = Intent.Scripted.new()
		ride.ball.source.hold = {"jump_held": true}
		ride.ball.set_process(false)
		ride.ball.kit.set_on(Augments.GLIDE, true)
		ride.ball.reset_to(from, Vector3.DOWN * 4.0)
		ride.ball.state.air_actions = 0
		rides.append(ride)
	var step := 1.0 / Engine.physics_ticks_per_second
	for k in ceili((DOWN_WITHIN_S + 1.0) / step):
		await physics_frame
		for ride: Ride in rides:
			if ride.down_s < 0.0:
				_step(ride, step, (k + 1) * step)
		if rides.all(func(ride: Ride) -> bool: return ride.down_s >= 0.0):
			break
	for ride: Ride in rides:
		for node: Node in [ride.rig, ride.ball, ride.events]:
			node.queue_free()
	await physics_frame
	return rides


func _step(ride: Ride, step: float, now: float) -> void:
	var at: Vector3 = ride.ball.ball_position() - ride.centre
	var velocity: Vector3 = ride.ball.state.velocity
	ride.top = maxf(ride.top, at.y)
	ride.fastest_fall = maxf(ride.fastest_fall, -velocity.y)
	if at.y < FLOOR_M:
		ride.down_s = now
		return
	if ride.steered:
		var want := Vector3(-at.x, 0.0, -at.z) * 1.5 - Vector3(velocity.x, 0.0, velocity.z)
		ride.ball.source.hold["move"] = Vector2(0.0, clampf(want.length() * 0.3, 0.0, 1.0))
		if want.length() > 0.05:
			ride.ball.drive_basis = Basis.looking_at(want)
	var thermal: Dictionary = ride.rig.thermals[0]
	var air: RisingAir = thermal["air"]
	if T.plant_active("--plant-forgetful") and at.y > float(thermal["spec"]["height"]):
		ride.rig.rest_air()
	for fact: Dictionary in ride.rig.step(step, ride.ball.ball_position(), velocity, ride.ball.kit, false):
		if fact["kind"] == "accel":
			ride.ball.add_external_accel(fact["accel"])
		elif fact.has("loud") and fact["loud"] < 1.0 and ride.quiet_s < 0.0:
			ride.quiet_s = now
	var drawn = thermal["looks"][0].get_shader_parameter("shown")
	if ride.thin_s < 0.0 and drawn != null and drawn < 1.0:
		ride.thin_s = now
	if ride.weak_s < 0.0 and air.lift() < 1.0:
		ride.weak_s = now
	if now <= RisingAir.UNTOUCHED_S and (air.lift() < 1.0 or air.shown < 1.0 or air.lag_s > 0.0 or ride.thin_s >= 0.0 or ride.quiet_s >= 0.0):
		ride.early_change = true


func _clock() -> void:
	var air := RisingAir.new()
	air.carry(RisingAir.CARRIES_S + RisingAir.FADE_S)
	air.step_shown(0.1)
	t.eq("spent air lifts nothing", air.lift(), 0.0)
	t.near("and is drawn thin", air.shown, RisingAir.LEAST_SHOWN, 0.001)
	air.step_shown(60.0)
	t.eq("a minute outside gives nothing back", air.lift(), 0.0)
	air.rest()
	t.eq("ground under the ball gives it all back", air.lift(), 1.0)
	air.step_shown(0.1)
	t.check("and the look returns without a jump", air.shown > RisingAir.LEAST_SHOWN and air.shown < 0.5, "%.2f" % air.shown)
	air.step_shown(RisingAir.RECOVER_S)
	t.eq("until it is whole", air.shown, 1.0)
	var hopping := RisingAir.new()
	var touring := RisingAir.new()
	for i in 20:
		for air_and_trip: Array in [[hopping, RisingAir.HOP_S * 0.5], [touring, RisingAir.HOP_S * 2.0]]:
			air_and_trip[0].carry(0.25)
			air_and_trip[0].leave(air_and_trip[1])
	t.check("hops at the top count as time in the air", hopping.lift() < 1.0, "%.2f" % hopping.lift())
	t.eq("real trips outside do not", touring.lift(), 1.0)
	var wide := RisingAir.new({"carries_s": 20.0})
	wide.carry(RisingAir.CARRIES_S + RisingAir.FADE_S)
	t.eq("a park row can name a longer time", wide.lift(), 1.0)
	for given: Array in [["thermal", 7.0, true], ["thermal", 6.9, false], ["thermal", "9", false], ["valve", 9.0, false]]:
		var found := ParkSchema.carries_wrong({"kind": given[0], "carries_s": given[1]})
		t.eq("a %s row with carries_s %s" % [given[0], given[1]], found == "", given[2])
