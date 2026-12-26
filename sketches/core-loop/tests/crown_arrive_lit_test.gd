# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-no-post -> [lit: the post he sits on is the goal at once]
# PLANT --plant-endless -> [burnt out: who only waits is shown the way from the ball to the post]
extends SceneTree

# The Crown's last fight begins for a ball that comes up the road, in the whole game, at 60, 90 and 120 Hz. With a bolt
# on it, the post the Warden sits on is its goal from the first tick, and a delivery there is his first hit. If the bolt
# burns out on the way the storm first shows a waiting player where it goes, and then he hops on as he always does, and nothing is lost but the bolt. Without one the fight begins as
# before. No blow lands that no mark on the ground has told of. `-- hz=90` runs one clock alone.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const CROWN := 6
const FROM := Vector3(0, 0, 350)
const PACE := 25.0
const PUSH := 60.0
const HOPS_WITHIN_S := 4.0
const FIGHT_S := 24.0
# The shortest time a mark lies there before its blow.
const TOLD_S := 0.5

var _t := T.new("crown_arrive_lit_test")
var _game
var _clock := 0.0
var _marked_at := INF
var _blows: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.events.player_hit.connect(func(_amount, _source): _blows.append(_clock - _marked_at))
	var normal := Engine.physics_ticks_per_second
	var clocks := [60, 90, 120]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			clocks = [int(arg.trim_prefix("hz="))]
	for hz: int in clocks:
		Engine.physics_ticks_per_second = hz
		await _lit(hz)
		await _burnt(hz)
		await _dark(hz)
	Engine.physics_ticks_per_second = normal
	_game.free()
	quit(_t.verdict())


func _arrive(bolt: bool):
	_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
	for i in 10:
		await physics_frame
	var field = _game.world.strike_field()
	_clock = 0.0
	_marked_at = INF
	_blows.clear()
	if bolt:
		field.carry.take()
	for i in Engine.physics_ticks_per_second * 8:
		_game.player.reset_to(_game.ctx.terrain.drop_point(FROM.x, FROM.z, 1.05))
		await physics_frame
		if field.relay != null:
			break
	if T.plant_active("--plant-no-post"):
		field.relay.destination = Vector3.INF
	return field


# One tick of a ball that keeps its pace towards `goal`, or lies still without one.
func _roll(goal: Vector3) -> void:
	var ball: Vector3 = _game.player.ball_position()
	var body: RigidBody3D = _game.player.body()
	var to := Vector3(goal.x - ball.x, 0.0, goal.z - ball.z) if goal.is_finite() else Vector3.ZERO
	if _game.player.state.grounded and to.length() > 1.0:
		var way := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z).move_toward(to.normalized() * PACE, PUSH / Engine.physics_ticks_per_second)
		body.linear_velocity = Vector3(way.x, body.linear_velocity.y, way.z)
	await physics_frame
	_clock += 1.0 / Engine.physics_ticks_per_second
	if _marked_at == INF and get_nodes_in_group("threat").any(func(mark): return mark.is_inside_tree() and mark.visible):
		_marked_at = _clock


func _told(label: String) -> void:
	_t.check("%s: every blow was told on the ground first" % label, _blows.all(func(after): return after >= TOLD_S), str(_blows))


func _lit(hz: int) -> void:
	var label := "%d Hz, lit" % hz
	var field = await _arrive(true)
	var hand = _game.flow.warden
	var post: Vector3 = field.relay.target()
	_t.check("%s: the post he sits on is the goal at once" % label, post.is_finite() and field.carry.seconds_left() > 0.0
		and Vector2(post.x - hand.global_position.x, post.z - hand.global_position.z).length() < 3.0, "%s, he at %s" % [post, hand.global_position])
	var pieces: int = hand.chunks_left()
	while _clock < 8.0 and hand.chunks_left() == pieces:
		await _roll(field.relay.target())
	_t.check("%s: the bolt from the road is his first hit" % label, hand.chunks_left() == pieces - 1, "%d of %d pieces after %.1f s" % [hand.chunks_left(), pieces, _clock])
	_t.eq("%s: and it is spent" % label, field.carry.seconds_left(), 0.0)
	var hit_at := _clock
	while _clock < hit_at + 10.0 and not field.relay.source.is_finite():
		await _roll(Vector3.INF)
	_t.check("%s: then he hops on and calls the next one down" % label, field.relay.source.is_finite(), "%.1f s after the hit" % (_clock - hit_at))
	_told(label)


func _burnt(hz: int) -> void:
	var label := "%d Hz, burnt out" % hz
	var field = await _arrive(true)
	var hp: float = _game.run.hp
	var post: Vector3 = field.relay.target()
	var shown := []
	field.relay.bolt.connect(func(from: Vector3, to: Vector3): shown.append([from if not T.plant_active("--plant-endless") else Vector3.INF, to, _game.player.ball_position()]))
	while _clock < 10.0 and field.carry.seconds_left() > 0.0:
		await _roll(Vector3.INF)
	var out := _clock
	_t.check("%s: who only waits is shown the way from the ball to the post" % label, shown.all(func(line): return line[0].is_finite() and line[1].is_finite())
		and shown.any(func(line): return line[0].distance_to(line[2]) < 3.0 and line[1].distance_to(post) < 3.0), str(shown))
	_t.check("%s: losing it costs no strength" % label, _game.run.hp >= hp and _blows.is_empty(), "%.0f of %.0f, blows %s" % [_game.run.hp, hp, _blows])
	_t.check("%s: no post is marked any longer" % label, not field.relay.target().is_finite(), str(field.relay.target()))
	while _clock < out + HOPS_WITHIN_S and not field.relay.source.is_finite():
		await _roll(Vector3.INF)
	_t.check("%s: he hops on and the storm gives a new one" % label, field.relay.source.is_finite() and field.relay.target() == field.relay.source,
		"%.1f s later" % (_clock - out))
	_told(label)


func _dark(hz: int) -> void:
	var label := "%d Hz, without a bolt" % hz
	var field = await _arrive(false)
	_t.check("%s: nothing is marked before his first hop" % label, not field.relay.target().is_finite())
	while _clock < HOPS_WITHIN_S and not field.relay.source.is_finite():
		await _roll(Vector3.INF)
	_t.check("%s: he hops and the first bolt comes down" % label, field.relay.source.is_finite(), "after %.1f s" % _clock)
	var hand = _game.flow.warden
	var pieces: int = hand.chunks_left()
	while _clock < FIGHT_S and hand.chunks_left() == pieces:
		await _roll(field.relay.target())
	_t.check("%s: it is brought home" % label, hand.chunks_left() == pieces - 1, "after %.1f s" % _clock)
	_told(label)
