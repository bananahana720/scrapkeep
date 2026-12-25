extends SceneTree

# The line on the ground where a Warden's fight begins. A ball sees it from 45 m to the line and loses it past 60 m,
# whichever side it is on; while a ball charges the beacon from inside, the line stays however far it is. In all six
# parks, at 60, 90 and 120 Hz, it goes when the fight starts and is back after the restart. The Dam, the Flume,
# the Pit and the Crown have none: no line before, in or after the fight.
# Plants, each must turn this red: --plant-stays (the line comes back in the middle of a fight),
# --plant-lost (it does not come back after the restart), --plant-under-mast (it hides together with the mast).
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Beacon := preload("res://src/core/beacon.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const RATES := {1: 60, 2: 90, 3: 120, 4: 60, 5: 90, 6: 120}
const FADED_S := Beacon.RING_FADE_S + 0.2
# Near enough to see the line, and on the Dam, whose fight starts 82 m from the Warden, still before the fight.
const OUTSIDE_M := 40.0
# The rows of the Dam, the Pit and the Crown say so: in the first two the fight starts far outside the line. In the
# Flume the pump owns the floor and takes the line away.
const WITHOUT := ["park_dam", "park_flume", "park_pit", "park_crown"]
# The Pit's Warden wakes 130 m away, before any ball could see a line.
const AWAKE_BY_THEN := ["park_pit"]

var t := T.new("readiness_ring_test")
var g


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	await _distances()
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
	if T.plant_active("--plant-under-mast"):
		_line(g.flow.beacon).reparent(g.flow.beacon)
	for stage: int in RATES:
		Engine.physics_ticks_per_second = RATES[stage]
		await _fight(stage)
	g.free()
	quit(t.verdict())


# Also false when something above it is hidden.
func _drawn(beacon) -> bool:
	return _line(beacon).is_visible_in_tree()


func _line(beacon) -> MeshInstance3D:
	return beacon.ring_line()


# A beacon by itself, its ring 100 m wide, and a ball at so many metres from its middle.
func _distances() -> void:
	var beacon := Beacon.new()
	beacon.authored = false
	root.add_child(beacon)
	beacon.setup()
	beacon.place(Vector3.ZERO, 20.0, 100.0)
	t.check("nobody near, no line", not _drawn(beacon))
	for case: Array in [["70 m outside", 170.0, false], ["50 m outside, coming", 150.0, false], ["44 m outside", 144.0, true],
			["59 m outside, leaving", 159.0, true], ["61 m outside", 161.0, false], ["44 m inside the line", 56.0, true],
			["in the middle", 0.0, false]]:
		await _stand(beacon, case[1], true)
		t.eq("a ball %s sees the line" % case[0], _drawn(beacon), case[2])
	await _stand(beacon, 0.0, false)
	t.check("charging from the middle shows the whole line", _drawn(beacon))
	await _stand(beacon, 170.0, false)
	t.check("and it goes when the ball leaves", not _drawn(beacon))
	var before := _drawn(beacon)
	beacon.advance(0.0, Vector3(144.0, 0.0, 0.0), true)
	var ticks := 0
	while _paint(beacon) < 0.59 and ticks < 200:
		await physics_frame
		ticks += 1
	t.near("it fades in over half a second", ticks / float(Engine.physics_ticks_per_second), Beacon.RING_FADE_S, 0.05)
	t.check("from nothing", not before)
	beacon.place(Vector3.ZERO, 20.0, 100.0, null, false)
	await _stand(beacon, 100.0, false)
	t.check("a park that leaves the line out has none, charging or not", not _drawn(beacon) or _line(beacon).mesh == null)
	beacon.free()


func _paint(beacon) -> float:
	return (_line(beacon).material_override as ShaderMaterial).get_shader_parameter("shown")


func _stand(beacon, metres: float, is_sealed: bool) -> void:
	for i in int(FADED_S * Engine.physics_ticks_per_second):
		beacon.advance(0.0, Vector3(metres, 0.0, 0.0), is_sealed)
		await physics_frame


# The ball rests just outside the line, where it would see it, before the fight, in it and after the restart.
func _fight(stage: int) -> void:
	var what: String = ParkDefs.of(stage).map
	var has_line := what not in WITHOUT
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	await physics_frame
	await _rest()
	t.check("%s: before the fight the line is %s" % [what, "there" if has_line else "left out"], _drawn(g.flow.beacon) == has_line and g.flow.engaged() == (what in AWAKE_BY_THEN),
		"visible %s, engaged %s" % [_drawn(g.flow.beacon), g.flow.engaged()])
	g.ctx.spawner.strike(g.flow.warden, "ram", 400.0)
	await physics_frame
	t.check("%s: the fight starts" % what, g.flow.engaged())
	if T.plant_active("--plant-stays"):
		g.flow.beacon.place(g.flow.beacon.global_position, 20.0, g.flow.beacon.radius, null, has_line)
	await _rest()
	t.check("%s: in the fight the line is gone" % what, not _drawn(g.flow.beacon) and g.flow.engaged())
	g.run.damage(1000000.0, "warden")
	await physics_frame
	g.flow.retry_stage()
	await physics_frame
	if T.plant_active("--plant-lost"):
		g.flow.beacon.retire_ring()
	await _rest()
	t.check("%s: after the restart it is %s" % [what, "back" if has_line else "still left out"], _drawn(g.flow.beacon) == has_line and g.flow.engaged() == (what in AWAKE_BY_THEN),
		"visible %s, engaged %s" % [_drawn(g.flow.beacon), g.flow.engaged()])


func _rest() -> void:
	var ring = g.flow.beacon
	var at: Vector3 = g.world.terrain.drop_point(ring.global_position.x, ring.global_position.z - ring.radius - OUTSIDE_M, 1.0)
	for i in int(FADED_S * Engine.physics_ticks_per_second):
		if i % 10 == 0:
			g.player.reset_to(at)
		await physics_frame
