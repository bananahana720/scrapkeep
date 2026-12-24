extends SceneTree

# A ball rolls straight past the yard's one lobber and keeps its speed: when it warns, when it fires, how far off each shell lands.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/pass_table.gd -- --yard=one_lobber
# The word `alone` takes the lobber out of its pack.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const BESIDE := [6.0, 25.0, 45.0]
const PACES := [10.0, 15.0, 20.0, 28.0]
const FROM_M := 85.0

var _game
var _yard
var _hurt := 0.0


func _initialize() -> void:
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _yard == null:
		await physics_frame
		_yard = Yard.open(_game)
	_game.player.source = Intent.Scripted.new()
	_game.events.player_hit.connect(func(amount, _source): _hurt += amount)
	print("pass | in a pack | beside m | m/s | each shell: warns with the ball at m along > fires at > lands m from the ball | shells sent back | ball hurt | lobber")
	for beside in BESIDE:
		for pace in PACES:
			await _passes(beside, pace, not "alone" in OS.get_cmdline_user_args())
	quit(0)


# The ball's way is along x, so negative metres are before the lobber and positive ones past it.
func _passes(beside: float, pace: float, in_pack: bool) -> void:
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	var lobber: Node3D = _yard.pack[0]
	if not in_pack:
		lobber.remove_meta("pack_seq")
	var from := lobber.global_position
	var ball = _game.player
	ball.reset_to(_game.ctx.terrain.drop_point(from.x - FROM_M, from.z - beside, 1.0))
	var shells := []
	var warned := [INF]
	var back := {}
	_hurt = 0.0
	var fires := func(_origin: Vector3, landing: Vector3, flight: float) -> void:
		shells.append({"warned": warned[0], "fired": ball.ball_position().x - from.x, "at": landing, "left": flight, "off": INF})
	lobber.fired.connect(fires)
	var step := 1.0 / Engine.physics_ticks_per_second
	var charging := false
	while ball.ball_position().x - from.x < FROM_M + 10.0:
		ball.set_velocity_now(Vector3(pace, ball.state.velocity.y, 0.0))
		await physics_frame
		for shell in get_nodes_in_group("enemy_shot"):
			if shell.returned:
				back[shell.get_instance_id()] = true
		if not is_instance_valid(lobber) or lobber.is_dead():
			break
		if lobber.charge > 0.0 and not charging:
			warned[0] = ball.ball_position().x - from.x
		charging = lobber.charge > 0.0
		for shell in shells:
			shell.left -= step
			if shell.left <= 0.0 and shell.off == INF:
				var off: Vector3 = ball.ball_position() - shell.at
				shell.off = Vector2(off.x, off.z).length()
	var said := shells.map(func(shell): return "%.0f > %.0f > %.1f" % [shell.warned, shell.fired, shell.off])
	var beaten: bool = not is_instance_valid(lobber) or lobber.is_dead()
	print("pass | %s | %.0f | %.0f | %s | %d | %.0f | %s" % ["yes" if in_pack else "no", beside, pace, " ; ".join(said) if not said.is_empty() else "none",
		back.size(), _hurt, "beaten" if beaten else "stands"])
	_yard.pack.clear()
	_game.flow.retry_stage()
