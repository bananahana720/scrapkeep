# smoke: fixed-fps=90 args=--table=park
extends "res://tests/support/stay_rig.gd"

# What the race against the flood is worth at the Flume's Warden. A crew's sign stands lit by the road in, and a ball
# that stops there gets the crew. Once the flood is outrun the sign is dark and wears the player's tag, nobody comes to
# the yard, and no machine is sent into the Warden's fight. A run that is continued finds it so. Another job changes
# nothing here, and the next park knows nothing of it. The sign takes no speed from the ball.

const ContinuedRun := preload("res://tests/support/continued_run.gd")

const FLUME := 2
const ROLL := 22.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("flume_help_test")
	await _enter(FLUME, false)
	var locks = g.flow.gate
	var sign_at: Vector3 = locks.yard_sign().global_position
	t.check("the crew's sign stands lit", locks.yard_sign().lamp_lit())
	t.check("within sight of the Warden", sign_at.distance_to(g.flow.warden.global_position) < 90.0, "%.0f m" % sign_at.distance_to(g.flow.warden.global_position))
	await _through(sign_at)
	g.events.activity_done.emit("ambush_altar", sign_at)
	t.check("another job changes nothing here", locks.helps_won().is_empty() and locks.yard_sign().lamp_lit())
	t.check("a ball that stops in the yard gets the crew", await _crew_comes(sign_at))

	await _enter(FLUME, false)
	g.events.activity_done.emit("surge_run", sign_at)
	t.eq("the flood outrun: nobody comes", locks.helps_won(), ["nobody_comes"])
	t.check("the sign is dark at once", not locks.yard_sign().lamp_lit())
	t.check("a ball that stops in the yard meets nobody", not await _crew_comes(sign_at))
	await _fight(true)

	await _enter(FLUME, false)
	t.check("a new run starts with the sign lit", locks.yard_sign().lamp_lit() and locks.helps_won().is_empty())
	await _fight(false)
	await _enter(FLUME + 1, false)
	t.check("the next park knows nothing of it", locks.helps_won().is_empty() and locks.yard_sign() == null)
	g.free()
	await _continued()
	quit(t.verdict())


# The game is closed after the job and started again.
func _continued() -> void:
	var played := ContinuedRun.new(self, "flume_help_test")
	await played.start(FLUME)
	played.game.events.activity_done.emit("surge_run", played.game.player.shown_position())
	# The game writes a run that goes on every two seconds.
	await played.ticks(3 * _hz())
	t.check("the run is continued", await played.again())
	var locks = played.game.flow.gate
	t.check("continued: the sign is dark and nobody comes", not locks.yard_sign().lamp_lit() and locks.helps_won() == ["nobody_comes"])
	played.close()


func _through(at: Vector3) -> void:
	g.player.reset_to(g.ctx.terrain.drop_point(at.x - 12.0, at.z, 1.5), Vector3(ROLL, 0.0, 0.0))
	var slowest := INF
	var nearest := INF
	for i in _hz():
		await physics_frame
		slowest = minf(slowest, g.player.planar_velocity().length())
		nearest = minf(nearest, Vector2(g.player.shown_position().x - at.x, g.player.shown_position().z - at.z).length())
	t.check("a ball rolls through the sign", nearest < 1.0 and slowest > ROLL * 0.9, "%.1f m past it, %.1f m/s at the slowest" % [nearest, slowest])


func _crew_comes(at: Vector3) -> bool:
	var spot: Vector3 = g.ctx.terrain.drop_point(at.x - 6.0, at.z, 1.5)
	g.ctx.calm = false
	var came := false
	for i in 5 * _hz():
		if i % (3 * _hz()) == 0:
			g.player.reset_to(spot)
		await physics_frame
		came = came or g.flow.gate.lock_active()
		if came:
			break
	g.ctx.calm = true
	return came


# The Warden's own fight lets machines come between the ball's catches. After the job nobody does.
func _fight(helped: bool) -> void:
	var director = g.world.director
	g.events.warden_engaged.emit(FLUME)
	director.hold_crews("fight", false)
	t.eq("%s the job: crews are kept out of his fight" % ("with" if helped else "without"), director.paused, helped)
	if helped:
		g.flow.unseal()
		await physics_frame
		g.events.flow_changed.emit("gates")
		director.hold_crews("fight", false)
		t.check("he is beaten: crews may come again", not director.paused)


func _hz() -> int:
	return Engine.physics_ticks_per_second
