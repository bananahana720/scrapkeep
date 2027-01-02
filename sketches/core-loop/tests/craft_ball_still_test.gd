# smoke: timeout=120s fixed-fps=60
# guards: src/presentation/craft_ball.gd _notification build _follow_ball
extends SceneTree

# The shader keeps the pilot inside the shell, and for that it has to know where the ball is. Time can stand still while
# the ball is set down somewhere else (a loading screen, a picture): the pilot must be in the seat then too.
const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("craft_ball_still_test")
var game: Game
var player: PlayerBall


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	player = game.player
	player.source = Intent.Scripted.new()
	var flow: Flow = game.flow
	flow.press_start()
	flow.choose_class(1)
	for tick in 60:
		await physics_frame
	var _sits := t.check("the pilot sits in the ball", _looks().size() >= 3, "%d surfaces" % _looks().size())
	var _still := t.check("at rest the shader knows where the ball is", _off() < 0.01, "%.2f m off" % _off())
	player.set_velocity_now(Vector3(0.0, 0.0, -30.0))
	for tick in 6:
		await process_frame
	var velocity: Vector3 = player.state.velocity
	var speed := velocity.length()
	paused = true
	await process_frame
	var _ridden := t.check("and when time stops at full speed", _off() < 0.01, "%.2f m off at %.0f m/s" % [_off(), speed])
	player.reset_to(player.global_position + Vector3(60.0, 0.0, 0.0), Vector3.ZERO)
	for tick in 3:
		await process_frame
	var _moved := t.check("and when the ball is set down elsewhere while time stands still", _off() < 0.01, "%.2f m off" % _off())
	paused = false
	game.free()
	quit(t.verdict())


func _looks() -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	for view: MeshInstance3D in player.find_child("AnimatedPilot", true, false).find_children("*", "MeshInstance3D", true, false):
		for i in view.get_surface_override_material_count():
			var look := view.get_surface_override_material(i) as ShaderMaterial
			if look != null and look.get_shader_parameter("middle") is Vector3:
				found.append(look)
	return found


# How far from the ball the shader looks for its middle, at the worst of the pilot's surfaces.
func _off() -> float:
	var pod: Node3D = player.find_child("HeroPod", true, false)
	var worst := 0.0
	for look in _looks():
		var middle: Vector3 = look.get_shader_parameter("middle")
		worst = maxf(worst, middle.distance_to(pod.global_position))
	return worst
