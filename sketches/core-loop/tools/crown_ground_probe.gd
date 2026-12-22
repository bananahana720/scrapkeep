extends SceneTree

# Real-bake probe for plan-crown.md lines: `climb` (6/6) and `side` (6/6).
# Run with REAL_GROUND=1 (default) to leave the baked ground and contraptions untouched.
# Pass REAL_GROUND=0 to compare against the planner's in-memory ground swap from probe-highdraft.
#   REAL_GROUND=1 SET=climb,side godot --headless --audio-driver Dummy --path sketches/core-loop --script res://tools/crown_ground_probe.gd

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const RideRail := preload("res://src/world/ride_rail.gd")

const TOP := Vector3(0, 128, 470)
const LAND := [
	[-70, 70, -770, -420, 46, 20],
	[-90, 90, -330, -60, 74, 50],
	[-90, 90, 30, 250, 106, 88],
	[-300, -175, -250, -110, 44, 40],
]
const THROW := [
	["thrower_landing", Vector3(0, 22, -437), 9.0, Vector3(0, 78, -315), 46.0, 2.4],
	["thrower_yard", Vector3(0, 53, -77), 9.0, Vector3(0, 110, 45), 46.0, 2.4],
	["thrower_drum", Vector3(0, 91, 233), 9.0, Vector3(0, 136, 350), 46.0, 2.4],
]

var g
var real_ground := true
var gates := []
var lines := []
var nets := []
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	real_ground = OS.get_environment("REAL_GROUND") != "0"
	StageLocks.active = false
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	await process_frame
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	for _i in 30:
		await physics_frame
	g.ctx.calm = true
	g.run.set_max_hp(99999.0)
	g.flow.enter_stage(6, Vector3.ZERO, false)
	for i in 400:
		await physics_frame
		if i > 90 and _ground() != null and _ground().is_ready() and _ground().tiles.size() == _ground().TILE_COUNT:
			break
	g.run.set_max_hp(99999.0)
	if real_ground:
		for c in g.world.contraptions.values():
			c.live = true
	else:
		for c in g.world.contraptions.values():
			c.live = false
		_swap_in_memory()
	print("CROWN_PROBE booted map=%s real_ground=%s ticks=%d" % [
		g.ctx.terrain.map().title, str(real_ground), Engine.physics_ticks_per_second])
	var sets := OS.get_environment("SET")
	if sets == "":
		sets = "climb,side"
	for one in sets.split(","):
		await _run_set(one)
	print("crown_ground_probe: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures == 0 else 1)


func _ground():
	for n in root.find_children("Tiles", "", true, false):
		var t = n.get_parent()
		if "map_id" in t and String(t.map_id) == String(g.ctx.terrain.map().title):
			return t
	return null


func _h(x: float, z: float) -> float:
	return g.ctx.terrain.height(x, z)


func _swap_in_memory() -> void:
	var t = _ground()
	var r := Rect2(-800, -800, 1600, 1600)
	for ty in t.TILES_PER_SIDE:
		for tx in t.TILES_PER_SIDE:
			var ox: float = -t.HALF + tx * t.TILE_M
			var oz: float = -t.HALF + ty * t.TILE_M
			if not Rect2(ox, oz, t.TILE_M, t.TILE_M).grow(0.1).intersects(r):
				continue
			var hm = t.tiles[ty * t.TILES_PER_SIDE + tx].get_child(0).shape
			var d: PackedFloat32Array = hm.map_data
			for j in t.TILE_SIDE:
				for i in t.TILE_SIDE:
					var x: float = ox + i * t.STEP
					var z: float = oz + j * t.STEP
					var y := _plan_h(x, z)
					d[j * t.TILE_SIDE + i] = y
					t.heights[(ty * t.TILE_CELLS + j) * t.SIDE + tx * t.TILE_CELLS + i] = y
			hm.map_data = d
	nets = [[Rect2(-600, -780, 1200, 1520), -4.0, 0.0]]


func _plan_h(x: float, z: float) -> float:
	for l in LAND:
		if x >= l[0] and x <= l[1] and z >= l[2] and z <= l[3]:
			var end: float = maxf(0.0, z - (l[3] - 12.0)) * 0.9
			var flat: float = lerpf(l[4], l[5], (z - l[2]) / float(l[3] - l[2]))
			if x < -170.0:
				return flat
			var gate: float = smoothstep(16.0, 40.0, absf(z + 185.0)) if x < 0.0 else 1.0
			return flat + 0.004 * x * x * clampf((z - l[2]) / 60.0, 0.0, 1.0) * gate + end
	if x > -175.0 and x < -145.0 and z > -250.0 and z < -110.0:
		return 42.0 - (x + 175.0) * 0.75
	var rad := Vector2(x, z - TOP.z).length()
	if rad <= 135.0:
		return 128.0 + 8.0 * pow(rad / 135.0, 2.0)
	return 0.0


func _run_set(name: String) -> void:
	gates = [] if real_ground else THROW
	lines = []
	match name:
		"climb":
			var passed := 0
			for v in [12.6, 26.0]:
				for x in [-12.0, 0.0, 12.0]:
					var res := await _go("climb v%.1f x%.0f" % [v, x], Vector3(x, 0, -700), Vector3(0, 0, 1), v, {
						"secs": 60.0, "glide": false, "brakes": false,
						"steer": func(b, _t): return _aim(b),
						"stop": func(b): return b.distance_to(TOP) < 60.0 and g.player.state.grounded,
					})
					var ok := res.has("done") and float(res["v"]) >= 40.0
					if ok:
						passed += 1
					else:
						failures += 1
					print("[%s] v=%.1f t=%.1f end=%s -> %s" % ["climb v%.1f x%.0f" % [v, x], float(res["v"]), float(res["t"]), res["end"], "PASS" if ok else "FAIL"])
			print("CLIMB SUMMARY: %d/6 (>= 40 m/s)" % passed)
		"side":
			if not real_ground:
				lines = [["raft_line", Vector3(-240, 42, -135), Vector3(-55, 116, 34), 12.0, 26.0]]
			var passed := 0
			var clips := 0
			for v in [14.0, 26.0]:
				for z in [-193.0, -185.0, -177.0]:
					var res := await _go("side v%.0f z%.0f" % [v, z], Vector3(20, 0, z), Vector3(-1, 0, 0), v, {
						"secs": 45.0, "brakes": true, "glide": true,
						"hold": func(b): return b.x > -180.0,
						"stop": func(b): return b.z > 40.0 and g.player.state.grounded,
						"steer": func(b, _t): return (Vector3(-240, 42, -135) if b.x < -180.0 and b.z < -120.0 else (Vector3(0, 100, 100) if b.z > 0.0 else null)),
					})
					if int(res.get("clips", 0)) > 0:
						clips += int(res["clips"])
					var ok := res.has("done") and int(res.get("clips", 0)) == 0
					if ok:
						passed += 1
					else:
						failures += 1
					print("[%s] v=%.1f t=%.1f clips=%d end=%s -> %s" % ["side v%.0f z%.0f" % [v, z], float(res["v"]), float(res["t"]), int(res.get("clips", 0)), res["end"], "PASS" if ok else "FAIL"])
			print("SIDE SUMMARY: %d/6 (clips=%d)" % [passed, clips])


func _aim(b: Vector3) -> Vector3:
	for th in THROW:
		if b.z < (th[1] as Vector3).z - 3.0:
			return th[1]
	return TOP


func _go(label: String, at: Vector3, dir: Vector3, v: float, o: Dictionary) -> Dictionary:
	dir = dir.normalized()
	at.y = _h(at.x, at.z) + 1.15
	var hh: float = _h(at.x + dir.x * 4.0, at.z + dir.z * 4.0) - _h(at.x, at.z)
	if absf(hh) < 4.0:
		dir = Vector3(dir.x * 4.0, hh, dir.z * 4.0).normalized()
	g.world.ride = null
	g.player.source.hold = {}
	g.player.reset_to(at, dir * v)
	g.camera.snap(Vector3(dir.x, 0.0, dir.z).normalized())
	g.player.kit.set_on("glide", o.get("glide", true))
	var log := []
	var t := 0.0
	var secs: float = o.get("secs", 12.0)
	var last := at
	var last_sp := v
	var was_ride := false
	var was_ground := true
	var air := 0.0
	var rest := {}
	var clips := 0
	var out := {"clips": 0}
	while t < secs:
		var b: Vector3 = g.player.ball_position()
		var vel: Vector3 = g.player.state.velocity
		var target = o["steer"].call(b, t) if o.has("steer") else null
		var want := g.camera.yaw as float
		if target is Vector3:
			var to: Vector3 = target - b
			want = atan2(-to.x, -to.z)
		elif Vector2(vel.x, vel.z).length() > 2.0:
			want = atan2(-vel.x, -vel.z)
		g.camera.yaw = rotate_toward(g.camera.yaw, want, deg_to_rad(180.0) / 90.0)
		var hold := {"move": Vector2(0.0, 1.0)}
		if o.get("brakes", false) and target is Vector3 and g.player.state.grounded and g.world.ride == null and Vector2(vel.x, vel.z).length() > 12.0:
			var off := absf(Vector2(vel.x, vel.z).angle_to(Vector2(target.x - b.x, target.z - b.z)))
			if off > deg_to_rad(60.0):
				hold["brake_held"] = true
		var riding: bool = g.world.ride != null
		if o.get("glide", true) and (not o.has("hold") or o["hold"].call(b)) and not riding and not g.player.state.grounded and air > 0.12:
			hold["jump_held"] = true
			if g.player.state.air_actions > 0 and vel.y < 3.0:
				g.player.source.press = {"jump_pressed": true}
		g.player.source.hold = hold
		g.run.hp = 99999.0
		await physics_frame
		t += 1.0 / 90.0
		b = g.player.ball_position()
		vel = g.player.state.velocity
		var sp := vel.length()
		riding = g.world.ride != null
		if riding != was_ride:
			log.append("%s %.0f m/s (%.0f,%.0f,%.0f) t%.1f" % [
				"ON " + String(g.world.ride.kind) if riding else "OFF", sp, b.x, b.y, b.z, t])
			was_ride = riding
			air = 0.0
		var grounded: bool = g.player.state.grounded
		if grounded and not was_ground:
			if air > 0.6:
				log.append("land %.0f->%.0f (%.0f,%.0f,%.0f) t%.1f" % [last_sp, sp, b.x, b.y, b.z, t])
			air = 0.0
		if not grounded:
			air += 1.0 / 90.0
		was_ground = grounded
		if last_sp - sp > 9.0 and not grounded:
			clips += 1
			log.append("HIT %.0f->%.0f (%.0f,%.0f,%.0f) t%.1f %s" % [
				last_sp, sp, b.x, b.y, b.z, t, g.player.body().get_colliding_bodies().map(func(x): return str(x.name))])
		if not real_ground:
			for n in nets:
				if (n[0] as Rect2).has_point(Vector2(b.x, b.z)) and last.y > n[1] and b.y <= n[1] and vel.y < 0.0:
					var flat := Vector3(vel.x, 0.0, vel.z)
					g.player.set_velocity_now(flat + Vector3.UP * float(n[2]))
					g.player.state.air_actions = 1
			if not riding:
				for l in lines:
					if t - float(rest.get(l[0], -9.0)) > 2.0 and b.distance_to(l[1]) <= l[3]:
						rest[l[0]] = t
						g.world.ride = RideRail.line("line", b, l[2] - Vector3.UP * 1.3, Vector2(vel.x, vel.z).length(), l[4])
						g.player.set_velocity_now(g.world.ride.velocity_at(0.0))
						break
				for l in gates:
					if t - float(rest.get(l[0], -9.0)) > 2.0 and b.distance_to(l[1]) <= l[2]:
						rest[l[0]] = t
						g.world.ride = RideRail.arc("arc", b, l[3], Vector2(vel.x, vel.z).length(), l[4], l[5], 26.0)
						g.player.set_velocity_now(g.world.ride.velocity_at(0.0))
						break
		if o.has("stop") and o["stop"].call(b):
			log.append("DONE %.0f m/s (%.0f,%.0f,%.0f) t%.1f" % [sp, b.x, b.y, b.z, t])
			out["done"] = [t, sp, b]
			break
		last = b
		last_sp = sp
	out["end"] = last
	out["v"] = g.player.state.velocity.length()
	out["t"] = t
	out["clips"] = clips
	print("PROBE %s | %s | end (%.0f,%.0f,%.0f) %.0f m/s t%.1f" % [label, ", ".join(log), last.x, last.y, last.z, out["v"], t])
	return out
