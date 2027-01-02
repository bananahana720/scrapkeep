# smoke: timeout=120s (a dark ball rolls the player's own line; its front bites, its back lifts a curse)
extends SceneTree
# guards: src/combat/curse_ball.gd meeting

const Combat := preload("res://src/combat/combat.gd")
const CurseBall := preload("res://src/combat/curse_ball.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Look := preload("res://src/presentation/curse_ball_look.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

# `--plant-behind` lets it bite whoever it catches up, `--plant-stays` has it lift nothing, `--plant-teeth` draws teeth on
# its back as well, `--plant-late` marks its way no further for who rolls at it.

const PILOT := 0
const TICK := 0.05
const SPEED := 20.0

var _t := T.new("curse_ball_test")
var _run: RunState
var _player: PlayerBall
var _curse: CurseBall
var _bites := 0
var _wall := Vector3.UP
var _floats := false


func _initialize() -> void:
	_what_a_meeting_is()
	_its_shape_says_it()
	_it_climbs_as_it_nears()
	_it_is_seen_in_time()
	_in_the_game.call_deferred()


func _what_a_meeting_is() -> void:
	var ahead := Vector3.FORWARD
	var roll := ahead * SPEED
	var rows := [
		["head on", ahead, roll, -roll, "bite"],
		["it catches up a slower ball", ahead, roll, ahead * 8.0, ""],
		["a ball that stands", ahead, roll, Vector3.ZERO, ""],
		["it sleeps where the player stood", ahead, ahead, -roll, ""],
		["across before it", Vector3(0.8, 0.0, -1.8), roll, Vector3.LEFT * SPEED, "bite"],
		["across just behind its teeth", Vector3(2.0, 0.0, -0.9), roll, Vector3.LEFT * SPEED, "break"],
		["across well behind it", Vector3(3.2, 0.0, 1.1), roll, Vector3.LEFT * SPEED, "break"],
		["past its teeth, the other way", Vector3(2.1, 0.0, -0.6), roll, -roll, ""],
		["it crosses a ball that drifts", ahead, roll, Vector3(8.0, 0.0, 1.0), ""],
		["far before it", ahead * 3.0, roll, -roll, ""],
		["across behind it, fast", Vector3(0.7, 0.0, 0.7), roll, Vector3.LEFT * 30.0 + roll, "break"],
		["straight from behind, faster", -ahead, roll, ahead * 32.0, "break"],
		["straight from behind, hardly faster", -ahead, roll, ahead * 24.0, ""],
		["along with it, one behind the other", -ahead, roll, roll, ""],
	]
	for row: Array in rows:
		var ball_way: Vector3 = row[3]
		# It counts as if the ball came towards it.
		if "--plant-behind" in OS.get_cmdline_user_args() and row[0] == rows[1][0]:
			ball_way = -ball_way
		var _ok := _t.eq(String(row[0]), CurseBall.meeting(row[1], row[2], ball_way), row[4])


# Teeth stand where it bites and nowhere else, and nearly as wide as that.
func _its_shape_says_it() -> void:
	var widest := 0.0
	var aside := 0.0
	for vertex: Vector3 in Look.teeth().get_faces():
		# What is at the shell: the points reach past it.
		if vertex.length() > 1.05:
			continue
		if "--plant-teeth" in OS.get_cmdline_user_args():
			vertex.z = absf(vertex.z)
		widest = maxf(widest, vertex.angle_to(Vector3.FORWARD))
		aside = maxf(aside, vertex.z)
	var bites := acos(CurseBall.FRONT)
	var _ok := _t.check("no tooth stands outside of what bites", widest <= bites + 0.06, "%.2f of %.2f" % [widest, bites])
	_ok = _t.check("and they reach nearly to its edge", widest >= bites - 0.15, "%.2f of %.2f" % [widest, bites])
	_ok = _t.check("none points from its back", aside <= 0.0)
	# Seen from outside, faces run clockwise, and the volume they close comes out negative.
	var faces := Look.teeth().get_faces()
	var volume := 0.0
	for i in range(0, faces.size(), 3):
		volume += faces[i].dot(faces[i + 1].cross(faces[i + 2])) / 6.0
	_ok = _t.check("the teeth are solid from outside", volume < 0.0, "%.2f" % volume)


func _it_climbs_as_it_nears() -> void:
	var before := -1
	for metres: float in [Look.HEARD_M, 20.0, 12.0, 4.0]:
		var step: int = Look.RUNGS[Look.rung(metres)]
		var _ok := _t.check("at %d m it sounds higher than further off" % metres, step > before)
		_ok = _t.check("on a note of D minor", (Harmony.HOME + step) % 12 in [2, 5, 9])
		before = step
	# What is left at the camera, 6 m behind the ball or before it, by the engine's rule for a placed sound.
	for back: float in [6.0, -5.0]:
		var arrived := -INF
		var first := 0.0
		for metres: float in [84.0, 46.0, 34.0, 24.0, 12.0, 6.0]:
			var ear := metres + back
			var arrives := minf(Look.lift_db(metres, ear) - Look.TAKEN_DB + linear_to_db(18.0 / ear), 3.0) + linear_to_db(1.0 - ear / 140.0)
			var _louder := _t.check("from %d m it is not fainter than from further off" % metres, arrives >= arrived - 0.01, "%.1f dB" % arrives)
			first = arrives if arrived == -INF else first
			arrived = arrives
		var _clear := _t.check("from afar it is not lost, and near it is clearly louder", absf(arrived - first - 5.5) <= 1.5, "%.1f dB" % (arrived - first))
	var _heard := _t.check("its heart starts before its marks reach the ball", Look.HEARD_S > CurseBall.WARN_S + 0.4)
	var _loud := _t.check("near, it is clearly louder than from afar", Look.LOUD_DB[1] - Look.LOUD_DB[0] >= 4.0)
	_loud = _t.eq("no warning takes its level away", MixRows.room_db("warn_keg", Look.NEAR_SOUND, false), 0.0)
	for sound: String in [Look.NEAR_SOUND, "curse_ball_break"]:
		var _ok := _t.check("%s follows the music's key" % sound, sound in SfxBank.KEYED_SOUNDS)
		_ok = _t.check("%s is no enemy's warning" % sound, sound not in SfxBank.DANGER_SOUNDS)


# Two that roll at each other meet no sooner than WARN_S after the first mark, and the line is long enough for it.
func _it_is_seen_in_time() -> void:
	var way := Vector3.FORWARD * 22.0
	for comes: float in [0.0, 11.0, 22.0, 33.0]:
		var marked := CurseBall.warns_ahead(way, -way.normalized() * comes)
		if "--plant-late" in OS.get_cmdline_user_args():
			marked = CurseBall.WARN_S
		var left := marked * way.length() / (way.length() + comes)
		var _long := _t.check("rolled at with %d m/s it warns long enough" % comes, left >= CurseBall.WARN_S - 0.01, "%.2f s" % left)
	var _ok := _t.near("who rolls away changes nothing", CurseBall.warns_ahead(way, way), CurseBall.WARN_S, 0.01)
	_ok = _t.check("its line is long enough", CurseBall.WARN_S * CurseBall.FURTHER < CurseBall.LAG_S)
	_ok = _t.near("near, it is as large as what bites", Look.drawn_size(Look.TRUE_M), 1.0, 0.001)
	_ok = _t.near("and as it bites", Look.drawn_size(CurseBall.REACH), 1.0, 0.001)
	for metres: float in [1.2, 1.6, 2.0]:
		_ok = _t.check("at %.1f m its shell stays out of the ball" % metres, Look.drawn_size(metres) * Look.WIDE <= metres - PlayerBall.Tuning.RADIUS + 0.01)
	_ok = _t.check("from afar it is drawn larger", Look.drawn_size(40.0) > 1.4)
	# As large as it looks: each time the way to it is halved, it is at least 1.4 times as large.
	for metres: float in [46.0, 24.0, 12.0]:
		var grows := 2.0 * Look.drawn_size(metres * 0.5) / Look.drawn_size(metres)
		_ok = _t.check("from %d m to half of it, it grows clearly" % metres, grows >= 1.4, "%.2f" % grows)


func _in_the_game() -> void:
	var game := Measurement.MeasurementGame.new()
	game.test_mode = true
	root.add_child(game)
	while not game.ticked:
		await physics_frame
	Measurement.prepare(game, PILOT)
	_run = game.get("run")
	_player = game.get("player")
	var combat: Combat = game.get("combat")
	_curse = combat.curse_ball
	_curse.deal = func(_amount: float, _at: Vector3) -> void: _bites += 1
	var ctx: Object = game.get("ctx")
	ctx.set("calm", false)
	_roll(Vector3.FORWARD, 6.0)
	var _ok := _t.check("without a curse there is none", not _curse.live())
	var _stacks := _run.add_curse("altar", 2, "trade_pocket")
	if "--plant-stays" in OS.get_cmdline_user_args():
		var _wired := _run.curses_changed.connect(_put_back)
	_roll(Vector3.FORWARD, CurseBall.LAG_S - 0.5)
	_ok = _t.check("it takes its time", not _curse.live())
	_roll(Vector3.FORWARD, CurseBall.WARN_S + 1.0)
	_ok = _t.check("it rolls behind", _curse.live())
	var back := _player.ball_position().distance_to(_curse.where(CurseBall.LAG_S))
	_ok = _t.near("as far behind as the time says", back, SPEED * CurseBall.LAG_S, 2.5)
	_roll(Vector3.BACK, 3.0)
	_ok = _t.eq("turned round into its front: one bite", _bites, 1)
	_ok = _t.eq("and no curse lifted", _run.curse_stacks(), 2)
	_ok = _t.check("then it is gone for a while", not _curse.live())
	_roll(Vector3.FORWARD, CurseBall.REST_S + CurseBall.LAG_S + CurseBall.WARN_S + 1.0)
	_stand(CurseBall.LAG_S + 1.0)
	_ok = _t.eq("it hurts nobody who stands", _bites, 1)
	_ok = _t.check("it is still there", _curse.live())
	var off := _player.ball_position().distance_to(_curse.where(CurseBall.LAG_S))
	_ok = _t.check("and it waits, and does not roll into them", off > SPEED * CurseBall.LAG_S - 5.0, "%.1f m" % off)
	_ok = _t.check("while it waits it is silent", _curse.waits() and not _curse.rolls())
	_go(_player.ball_position() + Vector3.RIGHT * 4.0 * TICK, Vector3.RIGHT * 4.0)
	_ok = _t.check("who rolls slowly does not make it wait", not _curse.waits())
	_roll(Vector3.RIGHT, CurseBall.LAG_S + 0.6)
	_catch_its_back()
	_ok = _t.eq("its back was hit: one curse less", _run.curse_stacks(), 1)
	_ok = _t.eq("without a bite", _bites, 1)
	_ok = _t.check("it is after who is in play", _curse.hunts())
	# On the wall of a tube: its head, and with it all that is drawn larger, points away from the wall.
	_curse.reset()
	_wall = Vector3.LEFT
	_roll(Vector3.FORWARD, CurseBall.REST_S + CurseBall.LAG_S + CurseBall.WARN_S + 1.0)
	var head := _curse.stands().basis.y.normalized()
	_ok = _t.check("on a wall its head points away from the wall", head.dot(_wall) > 0.95, "%s" % head)
	_floats = true
	_roll(Vector3.FORWARD, 0.2)
	_floats = false
	var least := 1.0
	for i in roundi((CurseBall.LAG_S + 0.5) / TICK):
		_roll(Vector3.FORWARD, TICK)
		least = minf(least, _curse.stands().basis.y.normalized().dot(_wall))
	_ok = _t.check("and where the ball left it for a moment as well", least > 0.95, "%.2f" % least)
	_wall = Vector3.UP
	_it_is_never_in_the_ball()
	_it_finds_a_place_to_wait()
	await _it_stays_out_of_walls()
	_run.hp = 0.0
	_ok = _t.check("and not after who is dead", not _curse.hunts())
	quit(_t.verdict())


# Loops that take as long as it is behind, so that it rolls right in the player's ball; then off in a straight line.
func _it_is_never_in_the_ball() -> void:
	_roll(Vector3.FORWARD, CurseBall.REST_S)
	_curse.reset()
	var middle := _player.ball_position() + Vector3.RIGHT * 12.7
	var steps := roundi(CurseBall.LAG_S / TICK)
	var deepest := INF
	var nearest := INF
	var inside_live := false
	for i in steps * 3:
		# A little wider at first, so that it comes up beside the ball before it is in it.
		var to := middle + Vector3.LEFT.rotated(Vector3.UP, -TAU * (i + 1) / steps) * (12.7 + maxf(0.0, 3.5 - 3.5 * i / (steps * 2.0)))
		_go(to, (to - _player.ball_position()) / TICK)
		if i < steps:
			continue
		var off := _curse.where(CurseBall.LAG_S).distance_to(to)
		nearest = minf(nearest, off)
		inside_live = inside_live or (_curse.live() and off < CurseBall.INSIDE)
		if _curse.shown():
			var large := _curse.stands().basis.x.length() * Look.drawn_size(off)
			deepest = minf(deepest, off - PlayerBall.Tuning.RADIUS - large * Look.WIDE)
	var _ok := _t.check("the loop brings the two into one place", nearest < 0.5, "%.2f m" % nearest)
	_ok = _t.check("it is never drawn in the player's ball", deepest > -0.03, "%.2f m" % deepest)
	_ok = _t.check("it is gone, and can't bite", not _curse.shown() and not inside_live)
	_it_comes_back()
	# The same after one tick within it, and then far off.
	_go(_curse.where(CurseBall.LAG_S), Vector3.FORWARD)
	_it_comes_back()


func _it_comes_back() -> void:
	# Off in a straight line, faster than it: it comes back, and is seen for all of its warning before it can bite.
	var seen := 0.0
	for i in roundi(6.0 / TICK):
		_go(_player.ball_position() + Vector3.FORWARD * SPEED * 2.0 * TICK, Vector3.FORWARD * SPEED * 2.0)
		if _curse.live():
			break
		seen += TICK if _curse.shown() else 0.0
	var _ok := _t.check("it comes back, seen for as long as it warns", _curse.live() and seen >= CurseBall.WARN_S - TICK * 1.5, "%.2f s" % seen)


# A tight loop that ends where it began, by way of a jump: the nearest place on its own line, on ground, and not in the ball.
func _it_finds_a_place_to_wait() -> void:
	for jumps: bool in [false, true]:
		_curse.reset()
		_roll(Vector3.FORWARD, CurseBall.REST_S + CurseBall.LAG_S + 1.0)
		var middle := _player.ball_position() + Vector3.RIGHT * 8.0
		var steps := roundi(CurseBall.LAG_S / TICK)
		for i in steps:
			_floats = jumps and (i < 12 or i > steps - 12)
			var to := middle + Vector3.LEFT.rotated(Vector3.UP, TAU * (i + 1) / steps) * 8.0
			_go(to + Vector3.UP * (5.0 if _floats else 0.0), (to - _player.ball_position()) / TICK)
		_floats = false
		var ball := middle + Vector3.LEFT * 8.0
		_go(ball, Vector3.ZERO)
		_stand(0.5)
		var left := _curse.where(CurseBall.LAG_S)
		var _ok := _t.check("the loop left it in the air or in the ball", left.y > ball.y + 1.0 if jumps else left.distance_to(ball) < Look.SPACE_M - 1.0)
		var place := _curse.stands(_curse.rests_back(ball, Look.SPACE_M)).origin
		_ok = _t.check("it waits off the ball", place.distance_to(ball) >= Look.SPACE_M - 0.7, "%.1f m" % place.distance_to(ball))
		_ok = _t.near("and on the ground", place.y, ball.y, 0.01)


# Under a roof and before a wall, in flight: as large as it is drawn from afar, it is in neither.
func _it_stays_out_of_walls() -> void:
	var middle := Vector3(0.0, 400.0, 0.0)
	for normal: Vector3 in [Vector3.DOWN, Vector3.LEFT]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * 20.0
		shape.shape = box
		body.add_child(shape)
		root.add_child(body)
		body.global_position = middle - normal * 11.05
	# A tube of triangles, as the game's are, 5 m round and seen from inside.
	var tube_at := Vector3(0.0, 500.0, 0.0)
	var faces := PackedVector3Array()
	for i in 24:
		var a := Vector3.UP.rotated(Vector3.BACK, TAU * i / 24.0) * 5.0
		var b := Vector3.UP.rotated(Vector3.BACK, TAU * (i + 1) / 24.0) * 5.0
		var long := Vector3.BACK * 20.0
		faces.append_array([a - long, a + long, b - long, b - long, a + long, b + long])
	var tube := StaticBody3D.new()
	var skin := CollisionShape3D.new()
	var net := ConcavePolygonShape3D.new()
	net.backface_collision = true
	net.set_faces(faces)
	skin.shape = net
	tube.add_child(skin)
	root.add_child(tube)
	tube.global_position = tube_at
	for i in 3:
		await physics_frame
	var look := Look.new()
	root.add_child(look)
	var at: Vector3 = look.clear_of_walls(middle, Look.LARGEST)
	for normal: Vector3 in [Vector3.DOWN, Vector3.LEFT]:
		var off := (at - middle).dot(normal) + 1.05
		var _ok := _t.check("drawn large it is clear of a wall it was never on", off >= Look.LARGEST - 0.05, "%.2f m" % off)
	for turn: float in [0.0, 1.0, 2.5, 4.0]:
		var near := tube_at + Vector3.UP.rotated(Vector3.BACK, turn) * 3.9
		var kept := look.clear_of_walls(near, Look.LARGEST)
		var _in := _t.check("and clear of the roof of a tube", kept.distance_to(tube_at) <= 5.0 - Look.LARGEST + 0.05 and kept.distance_to(near) < 0.7,
			"%.2f m from its middle" % kept.distance_to(tube_at))
	look.queue_free()


func _put_back(stacks: int, key: String) -> void:
	if stacks < 2:
		var _again := _run.add_curse(key, 1, "trade_pocket")


func _roll(way: Vector3, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		_go(_player.ball_position() + way * SPEED * TICK, way * SPEED)


func _stand(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		_go(_player.ball_position(), Vector3.ZERO)


# Set down behind it, and after it half as fast again. Its own line is long enough for that.
func _catch_its_back() -> void:
	for i in 40:
		if not _curse.live():
			return
		var there := _curse.where(CurseBall.LAG_S)
		var way := (_curse.where(CurseBall.LAG_S - 0.1) - there).normalized()
		_go(there - way * maxf(0.5, 6.0 - i * 0.5), way * SPEED * 1.6)


func _go(to: Vector3, moves: Vector3) -> void:
	_player.body().global_position = to
	_player.state.velocity = moves
	_player.state.grounded = not _floats
	_player.state.contact_normal = Vector3.UP if _floats else _wall
	_curse.step(TICK)
