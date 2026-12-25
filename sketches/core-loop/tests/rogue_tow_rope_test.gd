extends SceneTree
# smoke: fixed-fps=60 timeout=240s

# A ball that has the crane's hook on it is the one that pulls. It rolls as if nobody were there, the crane
# comes along behind it, and the rope says so: it is made fast to the crane's foot, straight while the ball
# pulls and hanging once the ball is slower than its load.
# PLANT --plant-holds-back -> [60 Hz: the ball keeps its speed with the crane on its rope]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const OPEN_GROUND := Vector2(0.0, 456.0)
const BEHIND_M := 11.0
const ROLL_MPS := 26.0
const ROLL_S := 1.5
const KEEPS := 0.95
const DRAWN_M := 0.4
# It swings out from behind the eye first.
const SEEN := 0.6
# The ball rolls on for a tick before the rope is read.
const PULLS_M := 0.6

var t := T.new("rogue_tow_rope_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(1.0e6)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(1) and game.ctx.terrain.is_ready(1) and game.flow.in_play():
			break
	Engine.max_physics_steps_per_frame = 8
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _pulls(hz)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _pulls(hz: int) -> void:
	var says := "%d Hz: " % hz
	var free := await _roll(hz, false)
	var tied := await _roll(hz, true)
	t.check(says + "the crane has the ball on its hook", tied.tow > hz / 2, "%d ticks" % tied.tow)
	var kept := INF
	for i in mini(free.speeds.size(), tied.speeds.size()):
		kept = minf(kept, tied.speeds[i] / free.speeds[i])
	t.check(says + "the ball keeps its speed with the crane on its rope", kept >= KEEPS, "%.3f of the free roll at the least" % kept)
	t.check(says + "the crane comes along", tied.came > ROLL_MPS * ROLL_S * 0.5, "%.1f m" % tied.came)
	t.check(says + "the player sees it come along", tied.seen >= tied.tow * SEEN, "%d of %d ticks" % [tied.seen, tied.tow])
	t.check(says + "the rope starts at the crane's foot, on the ball's side", tied.reach <= DRAWN_M and tied.ahead > 0.0,
		"%.2f m past its foot at the most, %.2f m towards the ball at the least" % [tied.reach, tied.ahead])
	t.check(says + "it is straight while the ball pulls", tied.straight > 0 and tied.sags_pulled == 0, "%d ticks" % tied.straight)
	t.check(says + "it hangs once the ball is slower", tied.sag > 0.3, "%.2f m" % tied.sag)


# The same roll with the crane on the rope and with nobody there, then a ball that has slowed down.
func _roll(hz: int, tied: bool) -> Dictionary:
	var out := {"speeds": [], "tow": 0, "came": 0.0, "reach": -INF, "ahead": INF, "straight": 0, "seen": 0, "sags_pulled": 0, "sag": 0.0}
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, Tuning.RADIUS + 0.05), Vector3.BACK * ROLL_MPS)
	game.camera.snap(Vector3.BACK)
	var rogue: Node3D
	var stood := Vector3.ZERO
	if tied:
		rogue = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y - BEHIND_M, 4.8))
		rogue.live = func(): return true
		rogue.meet(1)
		rogue.started = true
		stood = rogue.global_position
		rogue.lay_hook(game.player.ball_position())
		rogue.begin_act(rogue.Act.STUCK)
	for i in roundi(ROLL_S * hz):
		await physics_frame
		if tied and T.plant_active("--plant-holds-back"):
			game.player.body().linear_velocity *= 0.995
		out.speeds.append(game.player.planar_velocity().length())
		if tied and rogue.act == rogue.Act.TOW:
			_reads(rogue, out)
	if not tied:
		return out
	out.came = rogue.global_position.distance_to(stood)
	game.player.reset_to(game.player.ball_position(), Vector3.BACK * 5.0)
	for i in hz:
		await physics_frame
		if rogue.act == rogue.Act.TOW:
			out.sag = maxf(out.sag, rogue.tow_slack())
	rogue.free()
	return out


func _reads(rogue: Node3D, out: Dictionary) -> void:
	out.tow += 1
	var rope := rogue.find_child("RivalRope", true, false) as Node3D
	var from: Vector3 = rope.global_position - rogue.global_position
	out.reach = maxf(out.reach, from.length() - rogue.half_height)
	out.ahead = minf(out.ahead, from.dot(rogue.global_position.direction_to(game.player.ball_position())))
	var cam: Camera3D = game.camera.cam
	out.seen += int(not rogue.gone_at_lens and cam.is_position_in_frustum(rogue.hitch()))
	if rogue.global_position.distance_to(game.player.ball_position()) > float(rogue.FISH.rope) + PULLS_M:
		out.straight += 1
		out.sags_pulled += int(rogue.tow_slack() > 0.0)
