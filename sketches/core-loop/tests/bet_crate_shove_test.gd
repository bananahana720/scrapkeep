extends "res://tests/support/stay_company_rig.gd"

# The bet crate stands in the ball's way (src/world/bet_crate.gd, src/world/shoved.gd): the ball never goes through it, it
# is shoved ahead and aside, its dial rattles, and the ball keeps its speed. No ram places a bet; E still does. The ball
# can lie on its lid and rolls off again. All of it is gone within 4.5 m of the lens.
# smoke: timeout=600s
# PLANT --plant-ghost -> [the ball never goes through it]
# PLANT --plant-brake -> [the ball keeps its speed]
# PLANT --plant-bet -> [a ram places no bet]
# PLANT --plant-lens -> [nothing of it is drawn near the lens]
# PLANT --plant-stuck -> [out of the ball's way]

const BetCrate := preload("res://src/world/bet_crate.gd")
const LensRoom := preload("res://src/world/lens_room.gd")
const Shoved := preload("res://src/world/shoved.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Enamel := preload("res://src/world/salvage_enamel.gdshader")
const BALL_R := 1.0
const LENS_M := 4.5
const CUT_AWAY := preload("res://assets/shaders/clear_view_prop.gdshader")
# How deep a ball may sit in it for one tick at the speeds below: less than one can see.
const SKIN_M := 0.12

var _bets := 0
var _knocks := 0


func _initialize() -> void:
	if T.plant_active("--plant-ghost"):
		_plant(Shoved, "	if deepest <= 0.0:", "	if deepest <= 10.0:")
	if T.plant_active("--plant-stuck"):
		_plant(Shoved, "	if _free.call(at, to):", "	if false:")
	if T.plant_active("--plant-brake"):
		_plant(BetCrate, "	var push := global_basis", "	ctx.player.add_velocity(velocity * -0.3)\n	var push := global_basis")
	if T.plant_active("--plant-bet"):
		_plant(BetCrate, "	var push := global_basis", "	fire()\n	var push := global_basis")
	if T.plant_active("--plant-lens"):
		_plant(LensRoom, "1.0 - smoothstep(", "0.0 * smoothstep(")
	_run.call_deferred()


func _plant(script: Resource, was: String, now: String) -> void:
	var code := script as GDScript
	assert(code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _run() -> void:
	await _start("bet_crate_shove_test")
	for hz: int in [60, 90, 120]:
		_alone(hz)
	_cornered()
	g.events.bet_resolved.connect(func(_id: String, _won: bool, _stake: int, _at: Vector3) -> void: _bets += 1)
	for stage in range(1, 7):
		await _enter(stage, true)
		await _in_park(stage)
	g.free()
	quit(t.verdict())


func _flat(_x: float, _z: float) -> float:
	return 0.0


# The rule by itself, on flat ground, where the ball always goes straight on.
func _alone(hz: int) -> void:
	for speed: float in [3.0, 12.0, 24.0, 45.0]:
		for off: float in [0.0, 0.7, -1.6, 2.1]:
			var thing := Shoved.new(Vector3.ZERO, 0.4, BetCrate.BLOCKS, func(_a: Vector3, _b: Vector3) -> bool: return true, _flat)
			var ball := Vector3(off, 1.0, -6.0)
			var velocity := Vector3(0.0, 0.0, speed)
			var deep := 0.0
			var knocks := 0
			for i in int(16.0 / speed * hz) + hz:
				knocks += int(thing.step(1.0 / hz, ball, velocity) > 0.0)
				ball += velocity / hz
				deep = maxf(deep, _depth(ball, thing.at, thing.turn))
			var told := "%d Hz, %.0f m/s, %.1f m off the middle" % [hz, speed, off]
			t.check("%s: the ball never goes through it" % told, deep < SKIN_M, "%.3f m deep" % deep)
			t.check("%s: struck, and lying still again out of the ball's way" % told, knocks >= 1 and thing.still() and absf(thing.at.x - off) > 2.0 and thing.lift == 0.0,
				"%d knocks, at %s" % [knocks, thing.at])
			t.check("%s: it is not thrown far" % told, thing.at.length() < BetCrate.MOST_M, "%.1f m" % thing.at.length())


# With no room to go it is tossed over the ball instead, and comes down where it stood.
func _cornered() -> void:
	for speed: float in [0.6, 5.0, 20.0, 45.0]:
		_corner(speed)


func _corner(speed: float) -> void:
	var thing := Shoved.new(Vector3.ZERO, 0.0, BetCrate.BLOCKS, func(_a: Vector3, _b: Vector3) -> bool: return false, _flat)
	var ball := Vector3(0.3, 1.0, -6.0)
	var high := 0.0
	var deep := 0.0
	var hz := Engine.physics_ticks_per_second
	for i in int(12.0 / speed * hz) + 2 * hz:
		thing.step(1.0 / hz, ball, Vector3(0.0, 0.0, speed))
		ball.z += speed / hz
		high = maxf(high, thing.lift)
		deep = maxf(deep, _depth(ball, thing.at + Vector3.UP * thing.lift, thing.turn))
	t.check("cornered at %.1f m/s: up over the ball and down again" % speed, high > 1.8 and high < 3.5 and thing.lift == 0.0 and thing.at == Vector3.ZERO, "%.2f m up" % high)
	t.check("cornered at %.1f m/s: the ball never goes through it" % speed, deep < 0.35, "%.3f m deep" % deep)


func _in_park(stage: int) -> void:
	var crate: BetCrate = null
	for device in g.world.interact.devices:
		if device is BetCrate:
			crate = device
	t.check("stage %d has its crate" % stage, crate != null)
	if crate == null:
		return
	g.run.add_core("test", crate.global_position)
	var home := crate.global_position
	await _look_at_paint(crate, stage)
	var rams := 0
	for way: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		if _clear_run(crate, way):
			rams += 1
			await _ram(crate, way, 24.0 if way.z != 0.0 else 9.0, "stage %d, from %s" % [stage, way])
	t.check("stage %d: most ways to it are open" % stage, rams >= 3, "%d of 4" % rams)
	t.check("stage %d: it stays near its place" % stage, crate.global_position.distance_to(home) < BetCrate.MOST_M + 3.0, "%.1f m" % crate.global_position.distance_to(home))
	t.check("stage %d: a ram places no bet" % stage, _bets == 0 and not crate.rolling and not crate.spent and g.run.bonus_cores >= 1, "%d bets, %d cores" % [_bets, g.run.bonus_cores])
	if stage == 1:
		await _on_the_lid(crate)
	_bets = 0
	crate.fire()
	await _ticks(int(1.6 * Engine.physics_ticks_per_second))
	t.check("stage %d: afterwards it still takes a bet" % stage, _bets == 1 and crate.spent, "%d bets" % _bets)
	_bets = 0


func _start_of(crate: BetCrate, way: Vector3) -> Vector3:
	var from := crate.global_position - way * 5.0 + way.cross(Vector3.UP) * 0.4
	from.y = g.ctx.terrain.height(from.x, from.z) + 1.05
	return from


# No rock or wall where the ball starts and on its way.
func _clear_run(crate: BetCrate, way: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	for i in 6:
		var at := _start_of(crate, way) + way * i
		query.transform.origin = Vector3(at.x, g.ctx.terrain.height(at.x, at.z) + 1.5, at.z)
		if not root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty():
			return false
	return true


func _ram(crate: BetCrate, way: Vector3, speed: float, told: String) -> void:
	var foot := crate.global_position
	var from := _start_of(crate, way)
	var dial := crate.find_child("DialMount", true, false) as Node3D
	var met: Dictionary = await _roll(crate, from, way * speed)
	var went := Vector2(crate.global_position.x - foot.x, crate.global_position.z - foot.z).length()
	t.check("%s: the ball never goes through it" % told, met["deep"] < SKIN_M, "%.3f m deep" % met["deep"])
	t.check("%s: the crate is shoved along the ground, out of the ball's way" % told, met["high"] < 0.3 and went > 1.0, "%.1f m, %.2f m up" % [went, met["high"]])
	t.check("%s: the dial rattles" % told, met["rattled"] > 0.05, "%.3f" % met["rattled"])
	g.player.reset_to(from - way * 12.0)
	await _ticks(int(2.5 * Engine.physics_ticks_per_second))
	t.check("%s: and stands straight again" % told, dial.basis.y.angle_to(Vector3.UP) < 0.0001 and crate.global_basis.y.angle_to(Vector3.UP) < 0.001)
	# The same way once more, now that it is gone.
	var alone: Dictionary = await _roll(crate, from, way * speed)
	t.check("%s: the ball keeps its speed" % told, met["after"] > alone["after"] * 0.97, "%.1f m/s, and %.1f with nothing there" % [met["after"], alone["after"]])
	g.player.reset_to(from - way * 12.0)
	await _ticks(int(2.5 * Engine.physics_ticks_per_second))


func _roll(crate: BetCrate, from: Vector3, velocity: Vector3) -> Dictionary:
	var out := {"deep": 0.0, "high": 0.0, "rattled": 0.0, "after": 0.0}
	var way := velocity.normalized()
	var dial := crate.find_child("DialMount", true, false) as Node3D
	g.player.reset_to(from, velocity)
	g.player.body().global_position = from
	for i in int((10.0 / velocity.length() + 0.1) * Engine.physics_ticks_per_second):
		await physics_frame
		var ball: Vector3 = g.player.ball_position()
		var at := crate.global_position
		out["deep"] = maxf(out["deep"], _depth(ball, at, crate.global_rotation.y))
		out["high"] = maxf(out["high"], at.y - g.ctx.terrain.height(at.x, at.z))
		out["rattled"] = maxf(out["rattled"], dial.basis.y.angle_to(Vector3.UP))
		if (ball - from).dot(way) < 6.5:
			out["after"] = g.player.state.velocity.dot(way)
	return out


# Dropped right on the dial, before it, and over the edge of the lid. A push as slow as a walk brings it down and away.
func _on_the_lid(crate: BetCrate) -> void:
	for off: float in [0.0, 0.6, 1.1, -1.3]:
		var told := "dropped %.1f m from the middle" % off
		var over := crate.global_position + Vector3(0.0, 7.4, 0.0) + crate.global_basis.z * off
		g.player.reset_to(over, Vector3.DOWN * 12.0)
		g.player.body().global_position = over
		var deep: float = await _deepest(crate, 0.8)
		var on: Vector3 = g.player.ball_position()
		g.player.reset_to(on, Vector3(0.0, 0.0, 3.0))
		g.player.body().global_position = on
		deep = maxf(deep, await _deepest(crate, 1.5))
		var end: Vector3 = g.player.ball_position()
		t.check("%s: the ball never goes through it" % told, deep < 0.3, "%.3f m deep" % deep)
		t.check("%s: it is not stuck" % told, end.y - g.ctx.terrain.height(end.x, end.z) < 1.4 and Vector2(end.x - on.x, end.z - on.z).length() > 2.0,
			"%s after %s" % [end, on])


func _deepest(crate: BetCrate, seconds: float) -> float:
	var deep := 0.0
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		deep = maxf(deep, _depth(g.player.ball_position(), crate.global_position, crate.global_rotation.y))
	return deep


# Everything of it that is drawn, but the prompt, goes when the lens comes near, and is back when it has left.
func _look_at_paint(crate: BetCrate, stage: int) -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	var was := root.get_camera_3d()
	lens.make_current()
	for step: Array in [[LENS_M - 0.1, 1.0, "nothing of it is drawn near the lens"], [LENS_M + 4.0, 0.0, "all of it is drawn from farther away"]]:
		# Straight before the dial, whose face is 0.2 m before its middle.
		lens.global_position = crate.to_global(Vector3(0.0, 4.6, 0.2 + float(step[0])))
		await _ticks(3)
		var wrong := []
		var seen := 0
		for view: MeshInstance3D in crate.find_children("*", "MeshInstance3D", true, false):
			var paint := view.material_override as ShaderMaterial
			var fade: Variant = view.get_instance_shader_parameter("rout_fade")
			seen += 1
			if paint == null or not paint.shader in [Enamel, CUT_AWAY] or (0.0 if fade == null else float(fade)) != step[1]:
				wrong.append(view.name)
		t.check("stage %d: %s" % [stage, step[2]], wrong.is_empty() and seen >= 6, "%d parts, wrong %s" % [seen, wrong])
	if is_instance_valid(was):
		was.make_current()
	lens.free()


# How deep a ball at `ball` is in a crate with its foot at `at`, turned by `turn`.
static func _depth(ball: Vector3, at: Vector3, turn: float) -> float:
	var local := Basis(Vector3.UP, turn).inverse() * (ball - at)
	var deep := 0.0
	for block: Dictionary in BetCrate.BLOCKS:
		var half: Vector2 = block["half"]
		var low := Vector3(-half.x, block["low"], -half.y)
		var high := Vector3(half.x, block["high"], half.y)
		var gap := local - local.clamp(low, high)
		deep = maxf(deep, BALL_R - gap.length())
	return deep


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
