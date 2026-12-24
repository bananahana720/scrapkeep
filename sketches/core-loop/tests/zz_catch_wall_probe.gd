extends SceneTree
# smoke: fixed-fps=90

# A log, no test: the flights of great_room_catch_test, with every contact and what the spin does between two of them.
# -- --air=now|repaired|free

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const WALL := "great_room_catch"
const RATES := [60, 90, 120]
const ALONG := 48.0
const SIDEWAYS := [0.0, 5.0, 9.0, 13.0, 17.0, 18.0, 19.0, 20.0, 21.0, 22.0, 24.0]
const OFFSETS := [-5.0, 0.0, 5.0, 8.0]
const WATCH_S := 7.0

var world: Node3D
var terrain
var mode := "now"


func _initialize() -> void:
	if T.new("catch_wall_probe").refused:
		return
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(d): return d["map"] == "park_sinkhole")})
	terrain.build(world)
	terrain.use(1)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--air="):
			mode = arg.trim_prefix("--air=")
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for f in await _fly({}, OFFSETS, SIDEWAYS):
			print("F|%s|%d|%.0f|%.0f|touched %s|kept %.3f|first %.1f|hardest %.2f|hops %d|end %s" % [mode, rate, f.off, f.side, f.touched, f.kept, f.first, f.hardest, f.hops, f.end])
			for line: String in f.log:
				print("E|%s|%d|%.0f|%.0f|%s" % [mode, rate, f.off, f.side, line])
	quit()


func _fly(change: Dictionary, offsets: Array, sideways: Array) -> Array:
	var row: Dictionary = terrain.map().contraptions.filter(func(r): return r["id"] == WALL)[0]
	var kept := row.duplicate(true)
	row.merge(change, true)
	var rig := _rig()
	var wall: Node = rig.get_node(WALL)
	var course = rig.tubes[0]["tube"].course
	var lip: Transform3D = course.frame(course.total - 2.0)
	await physics_frame
	var flights := []
	for off: float in offsets:
		for side: float in sideways:
			var push: Vector3 = lip.basis.z * ALONG + Vector3.RIGHT * side
			var flight := _ball(lip.origin + Vector3.RIGHT * off, push)
			flight.merge({"off": off, "side": side, "was": Vector2(push.x, push.z).length(), "first": 0.0, "touched": false, "kept": 1.0, "hardest": 0.0, "end": Vector3.ZERO, "hops": 0, "log": [], "on": "", "v": push, "w": Vector3.ZERO, "since": 0})
			flights.append(flight)
	for k in int(WATCH_S * Engine.physics_ticks_per_second):
		await physics_frame
		for f in flights:
			var v: Vector3 = f.ball.state.velocity
			_note(f, k, v, wall)
			if f.ball.body().get_colliding_bodies().any(func(b): return wall.is_ancestor_of(b)):
				if not f.touched:
					f.touched = true
					f.first = f.was
				# A rounded foot turns speed along the ground into speed up the wall, which is not lost.
				f.hardest = maxf(f.hardest, 1.0 - v.length() / maxf(f.was, 0.01))
				f.kept = 0.0
			f.was = Vector2(v.x, v.z).length()
			if f.touched:
				f.kept = maxf(f.kept, f.was / f.first)
	for f in flights:
		f.end = f.ball.ball_position().round()
		_drop(f)
	rig.free()
	row.assign(kept)
	await physics_frame
	return flights


func _rig() -> Contraptions:
	var rig := Contraptions.new()
	world.add_child(rig)
	rig.setup(terrain.map(), terrain.ground_callable(1), 14.0, 26.0)
	return rig


func _ball(at: Vector3, speed: Vector3) -> Dictionary:
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	ball.setup(Tuning.new(), events, at)
	ball.source = Intent.Scripted.new()
	ball.drive_basis = Basis(Vector3.UP, PI)
	ball.set_process(false)
	ball.reset_to(at, speed)
	ball.body().collision_layer = 0
	ball.body().contact_monitor = true
	ball.body().max_contacts_reported = 8
	ball.body().set("free_spin", mode == "free")
	if mode == "now":
		ball.body().set("steep_spin_s", 0.0)
	return {"ball": ball, "events": events}


func _drop(ride: Dictionary) -> void:
	ride.ball.queue_free()
	ride.events.queue_free()
	ride.erase("ball")
	ride.erase("events")


# One line each time the ball meets something or leaves it. "gives" is the speed its spin would give or take on level
# ground: two sevenths of how much faster its skin turns than it moves there.
func _note(f: Dictionary, k: int, v: Vector3, wall: Node) -> void:
	var st := PhysicsServer3D.body_get_direct_state(f.ball.body().get_rid())
	var n := Vector3.DOWN * 9.0
	var on := ""
	for i in st.get_contact_count():
		if st.get_contact_local_normal(i).y > n.y:
			n = st.get_contact_local_normal(i)
			on = "wall" if wall.is_ancestor_of(st.get_contact_collider_object(i)) else "floor"
	var w: Vector3 = st.angular_velocity
	if on != f.on or k == 0:
		var hz := Engine.physics_ticks_per_second
		if on == "wall" and f.on == "" and f.touched:
			f.hops += 1
		f.log.append("%.3f s after %d steps on %s|now %s n %s grounded %s|at %s|speed %.2f>%.2f|flat %.2f>%.2f|spin %.2f>%.2f|up spin %.2f>%.2f|gives %.2f>%.2f" % [
			k / float(hz), k - f.since, "air" if f.on == "" else f.on, "air" if on == "" else on, "-" if on == "" else "%.2f" % n.y, f.ball.state.grounded,
			f.ball.ball_position().round(), f.v.length(), v.length(), _flat(f.v), _flat(v), f.w.length(), w.length(), f.w.y, w.y, _gives(f.v, f.w), _gives(v, w)])
		f.since = k
	f.on = on
	f.v = v
	f.w = w


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


static func _gives(v: Vector3, w: Vector3) -> float:
	var flat := Vector3(v.x, 0.0, v.z)
	return (flat + (w.cross(Vector3.UP) * Tuning.RADIUS - flat) * 2.0 / 7.0).length() - flat.length()
