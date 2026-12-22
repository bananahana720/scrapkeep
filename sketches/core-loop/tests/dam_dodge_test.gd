# smoke: solo timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_dodge_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	await _approach(14.0, "centre")
	await _approach(14.0, "return")
	for speed in [14.0, 18.0, 24.0, 28.0]:
		for action in ["straight", "turn", "brake", "jump"]:
			await _approach(speed, action)
	game.free()
	quit(t.verdict())


func _approach(speed: float, action: String) -> void:
	var player = game.player
	var at: Vector3 = game.ctx.terrain.drop_point(0.0, 512.0, 1.02)
	player.source.hold.clear()
	var heading := Vector3.FORWARD if action == "return" else Vector3.BACK
	if action == "return":
		at = game.ctx.terrain.drop_point(0.0, 547.0, 1.02)
	player.reset_to(at, heading * speed)
	game.camera.snap(heading)
	var vent := Vent.new()
	var mark := at if action == "centre" else vent.predict(at, heading * speed)
	mark.y = game.ctx.terrain.height(mark.x, mark.z)
	vent.arm(mark)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var jumped := false
	var struck := false
	var elapsed := 0.0
	var seen := 0.0
	while vent.remaining > 0.0:
		player.source.hold = {"move": Vector2.DOWN}
		if elapsed > 0.25:
			match action:
				"turn":
					player.source.hold = {"move": Vector2.RIGHT}
				"brake":
					player.source.hold = {"brake_held": true}
				"jump":
					if not jumped and vent.remaining < 0.38:
						player.source.press["jump_pressed"] = true
						jumped = true
		await physics_frame
		elapsed += dt
		if root.get_camera_3d().is_position_in_frustum(mark + Vector3.UP * 0.36):
			seen += dt
		struck = vent.step(dt, player.shown_position())
	if speed == 24.0 and action == "straight":
		t.check("24 m/s approach shows the mark for 0.9 s", seen >= 0.9, str(seen))
	var gap: Vector3 = player.shown_position() - mark
	t.check("%s at %.0f" % [action, speed], struck == (action == "straight"), str([gap, elapsed]))
	t.check("single strike", not vent.step(dt, mark))
