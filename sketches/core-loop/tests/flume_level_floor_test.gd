# smoke: solo timeout=150s fixed-fps=90 (rolls a ball over the line where two ground tiles meet under the pump)
extends SceneTree
# guards: src/combat/warden_flume.gd install
# guards: src/world/park/park_terrain.gd _add_tile reset_for_tests

# The drum's floor is level, and nothing is to be seen where two ground tiles meet in it. A ball at any speed rolls over
# that line as it does over the rest, wherever its steps fall. A crater blown across the line goes as deep on both sides.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# A ball on level ground lifts off by no more than this, and gets no more than this upwards in a tick.
const LIFTS := 0.04
const KICK := 0.5
const ACROSS: Array[float] = [-24.0, -20.0, 14.7, 22.0]
var t := T.new("flume_level_floor_test")
var hz := Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in 3:
		await physics_frame
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 6:
		await physics_frame
	var p = game.player
	var middle: Vector3 = game.flow.warden.mount_driver.pressure.origin
	for speed: float in [15.0, 22.0, 30.0]:
		var lifts := 0.0
		var kick := 0.0
		var where := ""
		for x in ACROSS:
			for from: float in [-6.0, -6.1, -6.2]:
				p.reset_to(middle + Vector3(x, 1.02, from), Vector3.BACK * speed)
				game.camera.snap(Vector3.BACK)
				var was := 0.0
				# The first steps let the ball settle on the ground.
				for tick in roundi(hz * 10.0 / speed):
					await physics_frame
					var up: float = p.state.velocity.y
					if tick > 6:
						lifts = maxf(lifts, p.shown_position().y - middle.y - 1.0)
						if up - was > kick:
							kick = up - was
							where = "%.0f m aside at %.1f" % [x, p.shown_position().z - middle.z]
					was = up
		t.check("%.0f m/s: the ball stays on the floor" % speed, lifts <= LIFTS, "%.2f m" % lifts)
		t.check("%.0f m/s: nothing kicks it up" % speed, kick <= KICK, "%.1f m/s %s" % [kick, where])
	var ground = game.ctx.terrain.park_ground(2)
	var crater := middle + Vector3(-20.0, 0.0, 0.0)
	var before := _floor_at(p, crater)
	t.eq("the crater reaches into both tiles", ground.carve_heights(Vector2(crater.x, crater.z), 8.0, 4.0).shapes, 2)
	await physics_frame
	await physics_frame
	for side: float in [-2.0, 0.0, 2.0]:
		t.check("%.0f m beyond the line the crater is there to touch" % side, before - _floor_at(p, crater + Vector3.BACK * side) > 2.0,
				"%.2f m deep" % (before - _floor_at(p, crater + Vector3.BACK * side)))
	game.free()
	await physics_frame
	quit(t.verdict())


func _floor_at(p, at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 5.0, at + Vector3.DOWN * 20.0, 1, [p.body().get_rid()])
	return p.body().get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF).y
