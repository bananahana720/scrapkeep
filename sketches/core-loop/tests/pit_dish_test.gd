# smoke: timeout=300s fixed-fps=90 (the real Pit, the real ball, headless)
extends SceneTree

# The dish round the Pit's hoist holds nobody: a player who holds the stick outwards is out of it, whichever way that is
# and however fast the ball was.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const SPEEDS := [0.0, 10.0, 20.0]
const EVERY_DEG := 15
const OUT_SECONDS := 5.0
const WATCHED := 12.0
# The ball starts this far from the hub, clear of the cage.
const FROM := 7.0
const REST := 1.05

var t := T.new("pit_dish_test")


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	var player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	var pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if t.check("the Pit stands its hoist", pit != null):
		var hz := Engine.physics_ticks_per_second
		for speed: float in SPEEDS:
			var late := []
			var slowest := 0.0
			for deg in range(0, 360, EVERY_DEG):
				var way := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(deg))
				var from: Vector3 = pit.rig.global_position + way * FROM
				from.y = pit.rig.ground.height(from.x, from.z) + REST
				player.source.hold = {"move": Vector2(0, 1)}
				player.reset_to(from, way * speed)
				game.camera.snap(way)
				var out := INF
				for i in roundi(WATCHED * hz):
					pit.ore.clear()
					await physics_frame
					var ball: Vector3 = player.shown_position() - pit.rig.global_position
					if Vector2(ball.x, ball.z).length() > pit.rig.dish_radius:
						out = float(i) / hz
						break
				slowest = maxf(slowest, out)
				if out > OUT_SECONDS:
					late.append("%d deg: %s" % [deg, "never" if out == INF else "%.1f s" % out])
			print("DISH %.0f m/s: slowest way out %.1f s" % [speed, slowest])
			t.check("held outwards, a ball at %.0f m/s is out of the dish every way" % speed, late.is_empty(), "; ".join(PackedStringArray(late)))
	quit(t.verdict())
