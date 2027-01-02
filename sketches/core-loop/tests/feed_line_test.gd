extends SceneTree

# The cable from an engine to the rake it runs (feed_line.gd, canal_rake.gd), with a made-up ground and no game.
# (a) it stands less than 5 cm high, throws no shadow and has no body;
# (b) the dark needs 0.8 s from the engine to the magnet at 60, 90 and 120 Hz, and never comes back;
# (c) broke before the ball came, it stands dark at once;
# (d) a ball rides from the engine to the rake at 10 to 40 m/s on both sides of the road: neither the load nor the machine touches it,
#     and the load still falls once it is through. The same rides under a rake that waits 2.5 s and does not look do meet the load;
# (e) without power the magnet and the machine on it sink by less than a metre, within a second and a half, without a jerk, and stay
#     over the road, high enough to roll under;
# (f) a rake with no cable stops with its engine, as before;
# (g) a ball that stands near the landing place and presses straight at it from the tick the load lets go is not under it when it lands.
#     The same ball under a rake that counts only its speed is;
# (h) a load shot down over a ball breaks on top of it. Under a rake that does not feel the ball it goes on down through it.

const Rake := preload("res://src/world/canal_rake.gd")
const FeedLine := preload("res://src/world/feed_line.gd")
const Destructibles := preload("res://src/world/destructibles.gd")

const PLAIN := {"id": "rake", "at": [128, -222], "yaw_deg": 0, "span": 50, "rise": 19, "travel": 14, "period_s": 7.5, "scrap": 10, "crew": "crew"}
const ENGINE := Vector3(114, 0, -262)
const BALL_R := 1.0
const SPEEDS: Array[float] = [10.0, 12.0, 15.0, 20.0, 25.0, 30.0, 40.0]
const LATE_S := 2.5
const MOST_S := 0.8
# The ball's own drive, in m/s².
const PRESS := 34.0
# Rides start this much apart, so that the magnet is met all over its swing of 7.5 s.
const PHASES: Array[float] = [0.0, 1.5, 3.0, 4.5, 6.0]

var t := preload("res://tests/support/t.gd").new("feed_line_test")
var facts := []
var rate := Engine.physics_ticks_per_second


class LateRake extends Rake:
	var waited := 0.0

	func _run_power(delta: float) -> bool:
		var pieces: Destructibles = _pieces
		if pieces.state_of(_crew) != "intact":
			waited += delta
		_power = waited < LATE_S
		return _power

	func _clear_of_ball() -> bool:
		return true


# Looks where the ball rolls and forgets that it can press on.
class SpeedOnlyRake extends Rake:
	func _clear_of_ball() -> bool:
		var at := load_point()
		var ball := _ball()
		return Vector2(ball.x - at.x, ball.z - at.z).length() >= CLEAR_M


class NumbRake extends Rake:
	func _on_ball() -> bool:
		return false


class FakeGround:
	func height(x: float, z: float) -> float:
		return 0.03 * (x - 128.0) + 0.02 * (z + 222.0)


class FakeEvents:
	signal world_fact(kind: String, at: Vector3)
	@warning_ignore("unused_signal")
	signal hung_machine_ended(holder_id: String, how: String, at: Vector3)
	@warning_ignore("unused_signal")
	signal hung_machine_passed(holder_id: String)


class FakeState:
	var velocity := Vector3.ZERO


class FakeKit:
	var hooked := false
	var anchor_body: Variant = null
	var smash_left := 0.0


class FakePlayer:
	var at := ENGINE
	var state := FakeState.new()
	var kit := FakeKit.new()

	func ball_position() -> Vector3:
		return at


class FakeBody extends Node3D:
	@warning_ignore("unused_signal")
	signal died(at: Vector3, scrap: int)
	var hp := 60.0
	var max_hp := 60.0
	var held := false

	func hang(point: Vector3, _lean: Basis, _delta: float) -> void:
		held = true
		position = point

	func unhang(_velocity: Vector3) -> void:
		held = false


class FakeSpawner:
	var root: Node
	var made := []

	func spawn_enemy(_kind: String, at: Vector3) -> Node3D:
		var body := FakeBody.new()
		root.add_child(body)
		body.position = at
		made.append(body)
		return body


class FakeWorld:
	func attackers() -> int:
		return 6


class FakeRoot:
	var world := FakeWorld.new()


class FakeCtx:
	var root := FakeRoot.new()
	var terrain := FakeGround.new()
	var events := FakeEvents.new()
	var player := FakePlayer.new()
	var spawner := FakeSpawner.new()
	var destructibles: Destructibles
	var build: Variant = null


# A rake that stands, with what it stands in.
class Stood:
	var rake: Rake
	var pieces: Destructibles
	var ctx: FakeCtx


func _initialize() -> void:
	await process_frame
	_shape()
	_dark()
	_late_comer()
	_rides()
	_sinks()
	_no_cable()
	_presses()
	_breaks_on_ball()
	quit(t.verdict())


func _row(hangs: bool, feed := true) -> Dictionary:
	var row := PLAIN.duplicate()
	if feed:
		row["feed"] = [[114, -262], [107, -255], [103, -224.9]]
	if hangs:
		row["hangs"] = {"kind": "chaser", "up_m": 9}
	return row


func _stand(rake: Rake, row: Dictionary, draw := false) -> Stood:
	facts = []
	var ctx := FakeCtx.new()
	ctx.spawner.root = root
	var _linked := ctx.events.world_fact.connect(func(kind: String, at: Vector3) -> void: facts.append([kind, at]))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": 14.0})
	var _piece := pieces.add_piece({"id": "crew", "tier": 3, "at": ENGINE + Vector3.UP * 2.0, "size": Vector3(6, 5, 3), "hp": 60.0})
	ctx.destructibles = pieces
	root.add_child(rake)
	rake.setup(ctx, row, draw)
	var made := Stood.new()
	made.rake = rake
	made.pieces = pieces
	made.ctx = ctx
	return made


func _tick(made: Stood, delta: float) -> void:
	made.ctx.player.at += made.ctx.player.state.velocity * delta
	made.pieces.on_ball(Vector3.UP * 1000.0, Vector3.ZERO, 1, delta)
	made.rake._physics_process(delta)
	made.rake._process(delta)


func _go(made: Stood, seconds: float, hz := rate) -> void:
	for i in roundi(seconds * hz):
		_tick(made, 1.0 / hz)


func _break_engine(made: Stood) -> void:
	var _hit1 := made.pieces.hit_piece("crew", "ram", 999.0, ENGINE, Vector3.BACK, 14.0)


func _drop(made: Stood) -> void:
	for body: FakeBody in made.ctx.spawner.made:
		if is_instance_valid(body):
			body.free()
	made.rake.free()
	made.pieces.free()


func _shape() -> void:
	var made := _stand(Rake.new(), _row(false), true)
	var line: MeshInstance3D = made.rake.feed()
	var highest := 0.0
	var on_ground := 0
	for v: Vector3 in line.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var over: float = v.y - made.ctx.terrain.height(v.x, v.z)
		if v.x > 103.6 and v.z < -225.5:
			on_ground += 1
			highest = maxf(highest, over)
	var _c1 := t.check("(a) less than 5 cm over the ground", on_ground > 100 and highest < 0.05, "%.3f m, %d points" % [highest, on_ground])
	var _c18 := t.eq("(a) no shadow", line.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var _c19 := t.eq("(a) no body", line.find_children("*", "CollisionObject3D", true, false).size(), 0)
	var _c2 := t.check("(a) no script runs in it", not line.is_processing() and not line.is_physics_processing())
	_drop(made)


func _dark() -> void:
	for hz: int in [60, 90, 120]:
		var made := _stand(Rake.new(), _row(false))
		_go(made, 1.0, hz)
		var _c3 := t.check("(b) %d Hz: lit while the engine runs" % hz, made.rake.has_power() and made.rake.feed().dark_m() < 0.0)
		_break_engine(made)
		var after := 0.0
		var before := 0.0
		var steady := true
		while made.rake.has_power() and after < 5.0:
			_tick(made, 1.0 / hz)
			after += 1.0 / hz
			steady = steady and made.rake.feed().dark_m() > before
			before = made.rake.feed().dark_m()
		var _c4 := t.check("(b) %d Hz: dark within 0.8 s" % hz, after > 0.7 and after <= MOST_S + 0.0001 and steady, "%.3f s" % after)
		_go(made, 3.0, hz)
		var _c5 := t.check("(b) %d Hz: and it stays dark" % hz, not made.rake.has_power() and made.rake.feed().dark_m() == made.rake.feed().long_m())
		_drop(made)


func _late_comer() -> void:
	var made := _stand(Rake.new(), _row(false))
	made.pieces.settle_broken("crew")
	_go(made, 1.0 / rate)
	var _c6 := t.check("(c) dark at once", not made.rake.has_power() and made.rake.feed().dark_m() == made.rake.feed().long_m())
	_drop(made)


# Rides past the engine as it breaks and on under the rake: how near the load came down, and whether anything touched the ball.
func _ride(rake: Rake, hangs: bool, speed: float, lane: float, wait: float) -> Dictionary:
	var made := _stand(rake, _row(hangs))
	var player: FakePlayer = made.ctx.player
	player.at = Vector3(lane, BALL_R, ENGINE.z - speed * 3.0)
	_go(made, wait)
	player.state.velocity = Vector3(0, 0, speed)
	_go(made, 3.0)
	_break_engine(made)
	var out := {"touched": false, "landed": INF, "fell": false}
	for i in 12 * rate:
		_tick(made, 1.0 / rate)
		if made.rake.phase in [Rake.FALLING, Rake.CARRYING]:
			out.touched = out.touched or _meets(made.rake.scrap_point(), Rake.LOAD_M * 0.5, player.at)
		for body: FakeBody in made.ctx.spawner.made:
			if body.held:
				out.touched = out.touched or _meets(body.position, Vector3.ONE * 1.5, player.at)
		if not out.fell and facts.any(func(f: Array) -> bool: return f[0] == "rake_load_landed"):
			out.fell = true
			out.landed = Vector2(facts[-1][1].x - player.at.x, facts[-1][1].z - player.at.z).length()
	_drop(made)
	return out


func _meets(middle: Vector3, half: Vector3, ball: Vector3) -> bool:
	return ball.distance_to(ball.clamp(middle - half, middle + half)) < BALL_R


func _rides() -> void:
	for hangs: bool in [false, true]:
		var bad := []
		var idle := []
		for speed in SPEEDS:
			for lane: float in [116.0, 122.0, 128.0, 134.0, 140.0]:
				for wait in PHASES:
					var ride := _ride(Rake.new(), hangs, speed, lane, wait)
					if ride.touched or ride.landed < Rake.CLEAR_M:
						bad.append([speed, lane, wait, ride])
					if not ride.fell and not hangs:
						idle.append([speed, lane, wait])
		var what := "machine" if hangs else "load"
		var _c20 := t.eq("(d) with a %s: nothing comes near the ball" % what, bad, [])
		if not hangs:
			var _c21 := t.eq("(d) and the load falls in every ride", idle, [])
	var met := 0
	for speed in SPEEDS:
		for lane: float in [122.0, 128.0, 134.0]:
			for wait in PHASES:
				met += 1 if _ride(LateRake.new(), false, speed, lane, wait).landed < Rake.HIT_M else 0
	var _c7 := t.check("(d) a rake that is late and does not look does meet the ball", met > 0, "%d rides" % met)


func _sinks() -> void:
	var made := _stand(Rake.new(), _row(true))
	made.ctx.player.at = Vector3(128, BALL_R, -300)
	_go(made, 8.0)
	_break_engine(made)
	while made.rake.has_power():
		_tick(made, 1.0 / rate)
	var last: Vector3 = made.rake.machine_point()
	var start: Vector3 = made.rake.load_point()
	var speed := 0.0
	var jerk := 0.0
	var lowest := INF
	for i in 6 * rate:
		_tick(made, 1.0 / rate)
		var now: Vector3 = made.rake.machine_point()
		var next := (now - last).length() * rate
		jerk = maxf(jerk, absf(next - speed) if i > 0 else 0.0)
		speed = next
		last = now
		lowest = minf(lowest, now.y - made.ctx.terrain.height(now.x, now.z))
		if i == int(rate * 3 / 2.0):
			var _c8 := t.check("(e) at rest after a second and a half", speed < 0.05, "%.2f m/s" % speed)
	var _c9 := t.check("(e) without a jerk", jerk < 0.35, "%.2f m/s from tick to tick" % jerk)
	var _c10 := t.check("(e) sunk by less than a metre", start.y - made.rake.load_point().y < 1.5 and made.rake.sag_m() > 0.5 and made.rake.sag_m() < 1.0, "%.2f m" % made.rake.sag_m())
	var _c11 := t.check("(e) over the road", absf(last.x - 128.0) < 1.0, "%.2f" % last.x)
	var _c12 := t.check("(e) and a ball rolls under it", lowest - 1.5 > BALL_R * 2.0 + 3.0, "%.1f m" % lowest)
	var _c13 := t.check("(e) the machine still hangs there", made.ctx.spawner.made[0].held and made.rake.phase == Rake.HOLDING)
	_drop(made)


func _no_cable() -> void:
	var made := _stand(Rake.new(), _row(false, false))
	_go(made, 1.0)
	_break_engine(made)
	_go(made, 1.0 / rate)
	var _c14 := t.check("(f) its load falls in the same tick", made.rake.phase == Rake.FALLING and not made.rake.has_power() and made.rake.feed() == null)
	_go(made, 4.0)
	var _c22 := t.eq("(f) and it has not sunk", made.rake.sag_m(), 0.0)
	_drop(made)


# How far from the ball the load lands that stands `off` m away until the load lets go, and INF if it never lets go.
func _press(rake: Rake, off: float, hz: int) -> float:
	var made := _stand(rake, _row(false))
	var player: FakePlayer = made.ctx.player
	player.at = Vector3(128, BALL_R, -400)
	_go(made, 1.0, hz)
	_break_engine(made)
	for i in 8 * hz:
		var land: Vector3 = made.rake.scrap_point()
		if made.rake.phase == Rake.FALLING:
			var way := Vector3(land.x - player.at.x, 0.0, land.z - player.at.z)
			player.state.velocity = player.state.velocity.move_toward(way * hz, PRESS / hz)
		elif made.rake.phase == Rake.CARRYING:
			player.at = Vector3(land.x, BALL_R, land.z - off)
		_tick(made, 1.0 / hz)
		if facts.any(func(f: Array) -> bool: return f[0] == "rake_load_landed"):
			var apart := Vector2(facts[-1][1].x - player.at.x, facts[-1][1].z - player.at.z).length()
			_drop(made)
			return apart
	_drop(made)
	return INF


func _presses() -> void:
	for hz: int in [60, 90, 120]:
		var under := []
		var fell := 0
		for off: float in [12.5, 16.0, 20.0, 24.0, 28.0, 32.0, 36.0]:
			var apart := _press(Rake.new(), off, hz)
			fell += 1 if apart < INF else 0
			if apart < Rake.HIT_M:
				under.append([off, apart])
		var _c23 := t.eq("(g) %d Hz: it never lands on a ball that presses on" % hz, under, [])
		var _c15 := t.check("(g) %d Hz: and it does fall for one far enough off" % hz, fell > 0, "%d of 7" % fell)
		var _c16 := t.check("(g) %d Hz: counting only the speed, it lands on the ball from 12.5 m" % hz, _press(SpeedOnlyRake.new(), 12.5, hz) < Rake.HIT_M)


# How many ticks a load shot down over a standing ball spends inside it.
func _inside(rake: Rake, hz: int) -> int:
	var made := _stand(rake, _row(false))
	made.ctx.player.at = Vector3(128, BALL_R, -400)
	_go(made, 1.0, hz)
	var _hit2 := made.pieces.hit_piece(rake.load_id(), "damage", INF, rake.load_point(), Vector3.DOWN, 0.0)
	var under: Vector3 = rake.scrap_point()
	made.ctx.player.at = Vector3(under.x, made.ctx.terrain.height(under.x, under.z) + BALL_R, under.z)
	var inside := 0
	for i in 3 * hz:
		_tick(made, 1.0 / hz)
		if rake.phase == Rake.FALLING and _meets(rake.scrap_point(), Rake.LOAD_M * 0.5, made.ctx.player.at):
			inside += 1
	var _c24 := t.eq("(h) %d Hz: it comes down once" % hz, facts.filter(func(f: Array) -> bool: return f[0] == "rake_load_landed").size(), 1)
	_drop(made)
	return inside


func _breaks_on_ball() -> void:
	for hz: int in [60, 90, 120]:
		var _c25 := t.eq("(h) %d Hz: the load is never inside the ball" % hz, _inside(Rake.new(), hz), 0)
		var _c17 := t.check("(h) %d Hz: one that does not feel the ball is" % hz, _inside(NumbRake.new(), hz) > 0)
