# smoke: solo timeout=240s fixed-fps=90 (hooks the pump from the bank in its last round and holds on)
extends SceneTree

# The last round is ridden on the bank. Whoever throws from up there and holds on is wound in round the pump, and the last
# horn runs ahead of the ball on that very circle. Holding on alone never wins: the line parts, and the player lives. Bursts are on and nobody fills the health up.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const T := preload("res://tests/support/t.gd")
# The view may turn faster than this only for a moment.
const FAST_VIEW := deg_to_rad(105.0)
var t := T.new("flume_hold_on_test")
var hz := Engine.physics_ticks_per_second
var game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	await _hold(0.0, 12.0, 1.0)
	await _hold(PI * 0.5, 18.0, -1.0)
	await _hold(PI, 26.0, 1.0)
	await _hold(-PI * 0.5, 22.0, -1.0)
	game.free()
	await physics_frame
	quit(t.verdict())


func _hold(from: float, speed: float, side: float) -> void:
	var case := "%.0f m/s from %.0f degrees" % [speed, rad_to_deg(from)]
	var p = game.player
	p.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	var driver = w.mount_driver
	var middle: Vector3 = driver.pressure.origin
	game.ctx.spawner.strike(w, "ram", 400.0)
	w.posture_model().chunks = 1
	await _frames(3)
	driver.swing.phase = 3
	driver.booms.standing.assign([true, false, false])
	driver.booms.live = 0
	var out := Vector3.RIGHT.rotated(Vector3.UP, from)
	var way := Vector3.UP.cross(out) * side
	var start: Vector3 = middle + out * 33.0
	start.y = game.ctx.terrain.height(start.x, start.z) + 1.05
	p.reset_to(start)
	await _frames(roundi(hz * 1.1))
	driver.swing.return_left = 0.0
	driver.swing.catch_crest()
	w.set_harpoon_anchor(true)
	p.reset_to(start, way * speed)
	game.camera.snap(way)
	await _frames(1)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	game.run.hp = game.run.max_hp
	var before := way
	var fast := 0
	var least := INF
	var full := 0
	var nearest := INF
	var parted := false
	for tick in hz * 8:
		await _frames(1)
		if not is_instance_valid(w) or w.hp <= 0.0:
			break
		var swing: Swing = driver.swing
		if swing.ready():
			full += 1
			var booms: Booms = driver.booms
			nearest = minf(nearest, booms.ahead())
		elif full > 0:
			parted = true
			break
		var v: Vector3 = p.planar_velocity()
		least = minf(least, v.length())
		# A view that follows the way the ball goes. With a view that stands still, holding forward would brake the ball.
		game.camera.yaw = atan2(-v.x, -v.z)
		fast += int(before.angle_to(v) > FAST_VIEW / hz)
		before = before.slerp(v.normalized(), 1.0) if v.length() > 1.0 else before
	t.check(case + ": holding on alone does not win", parted and is_instance_valid(w) and w.hp > 0.0)
	t.check(case + ": the line holds as long as the sign asks for the release", absf(float(full) / hz - driver.swing.FUSE) < 0.05, "%.2f s" % (float(full) / hz))
	t.check(case + ": the mouth is never passed", nearest > 0.1, "%.2f rad" % nearest)
	t.check(case + ": the ball never slows down", least > speed * 0.8, "%.1f m/s" % least)
	var _ok := t.check(case + ": the view turns fast only for a moment", float(fast) / hz < 1.2, "%.2f s" % (float(fast) / hz))
	_ok = t.check(case + ": the player lives", game.run.hp > 0.0, "%.0f" % game.run.hp)
