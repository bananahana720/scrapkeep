extends SceneTree
# guards: src/presentation/arena_waking_sieve.gd line_shaft
# guards: src/boss/waking.gd _struck _physics_process

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("waking_fight_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	var center: Vector3 = boss.arena_center()
	var start: Vector3 = game.player.shown_position()
	t.check("entry clears the upper sieve", start.y >= center.y + 27)
	for k in range(1, 4):
		var deck: StaticBody3D = boss.floor_bodies()[k]
		var wedges := 0
		for shape in deck.find_children("*", "CollisionShape3D", true, false):
			if shape.shape is ConvexPolygonShape3D:
				wedges += 1
				t.near("9 m between decks", shape.global_position.y - center.y, (4 - k) * 9.0)
				var depth := 0.0
				for p in shape.shape.points:
					depth = maxf(depth, -p.y)
				t.near("leaf underside", depth, 0.8)
		t.eq("six leaves", wedges, 6)
	for i in 20:
		Harness.hit(boss)
	t.eq("body spam cannot drop a sieve", boss.warden.chunks_left(), 4)
	t.eq("no stale posture instruction", boss.objective_text(), "Crack a floor plate")
	var ball = game.player
	var deck_at := center + Vector3.UP * 27
	for speed in [8.0, 14.0, 24.0, 32.0, 38.0]:
		if speed != 8.0:
			boss.exit_arena()
			boss.enter_arena(Vector3.ZERO)
		var f: Floors = boss.floors
		var at := Vector3.BACK * 18
		f.leaves[3] = Floors.TORN
		f.strike(at, true, 0.0)
		for i in Engine.physics_ticks_per_second * 16:
			f.tick(1.0 / Engine.physics_ticks_per_second, at)
		ball.reset_to(deck_at + at + Vector3.UP, Vector3.RIGHT * speed)
		game.events.slammed.emit(deck_at + at, 1.0, 1.0)
		var passed := false
		var worst := 0.0
		var last: float = speed
		for tick in 100:
			await physics_frame
			var v: float = ball.planar_velocity().length()
			worst = maxf(worst, last - v)
			last = v
			if ball.shown_position().y < deck_at.y - 2.0:
				passed = true
				break
		t.check("clean edge at %.0f m/s" % speed, passed and worst < 3.0 and boss.phase == 2,
			"largest one-tick loss %.3f" % worst)
		t.eq("music follows the descent", boss.music_state().phase, 2)
		# Enter again from the other direction with a live dive. The broken
		# leaf consumes the slam, so the deck below must not catch a plant.
		boss.exit_arena()
		boss.enter_arena(Vector3.ZERO)
		f = boss.floors
		f.leaves[3] = Floors.TORN
		f.strike(at, true, 0.0)
		for i in Engine.physics_ticks_per_second * 16:
			f.tick(1.0 / Engine.physics_ticks_per_second, at)
		ball.reset_to(deck_at + at + Vector3.UP * 3.0, Vector3.LEFT * speed + Vector3.DOWN * 24.0)
		ball.kit.slamming = true
		var landed := false
		for tick in 100:
			await physics_frame
			if boss.phase == 2 and ball.state.grounded and ball.shown_position().y < deck_at.y - 7.0:
				landed = true
				break
		var exit_speed: float = ball.planar_velocity().length()
		t.check("slam carries through landing at %.0f m/s" % speed,
			landed and ball.kit.plant_time <= 0.0 and exit_speed >= speed * 0.8, "landed %s at %.2f" % [landed, exit_speed])
	game.free()
	quit(t.verdict())
