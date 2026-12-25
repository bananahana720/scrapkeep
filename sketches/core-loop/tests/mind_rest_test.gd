extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindRest := preload("res://src/boss/mind_rest.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const T := preload("res://tests/support/t.gd")

# Half the width of a glove and the ball beside it.
const GLOVE_R := 2.5

# The end of the Mind is played through: the ball keeps its way and answers its player. Four gloves come down one after
# the other and the light goes with them. Then silence, and something below beats twice; where its third beat is due every
# light drops by a notch, and the beat comes late. Only then is the last glove held out and the victory shown.
#
# The band plays headless too, so in the fall the gloves come down on its stops; _clock() holds the time they keep
# without one. What the stops sound like is not checked here.

var _t := T.new("mind_rest_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	for rate in [60, 90, 120]:
		_clock(rate)
	await _win(_fall)
	await _win(_at_the_wall)
	quit(_t.verdict())


func _win(then: Callable) -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.victory_lap = false
	Harness.boot(game)
	Harness.enter_world(game, 3)
	game.run.set_max_hp(100000.0)
	var mod = Harness.module(game, 3)
	for i in 300:
		await physics_frame
	_t.check("no landmark hum beats under the fight", game.audio().engine.landmark_hum_held)
	mod.jump_to_phase(4)
	for i in 200:
		await physics_frame
	await Harness.fight(game, mod, 2000)
	for i in 3:
		await process_frame
	_t.check("nothing is marked as the thing to hit any more", not game.flow.in_play() and not game.hud.boss_spot.is_visible_in_tree())
	await then.call(game, mod)
	game.free()


func _clock(rate: int) -> void:
	var rest := MindRest.new()
	rest.begin([] as Array[float])
	var started := []
	var worst := 1.0
	var beats := []
	var over := INF
	while rest.clock < 15.0:
		var before := rest.red()
		if rest.silence_over():
			over = minf(over, rest.clock)
		for k in rest.step(1.0 / rate):
			started.append([k, snappedf(rest.clock, 0.05)])
		worst = maxf(worst, rest.red() - before + 1.0)
		if rest.beat_due() > 0.0:
			beats.append(snappedf(rest.clock + DeepBeat.LEAD_S, 0.05))
	_t.eq("%d Hz: four gloves start down in turn" % rate, started.map(func(s): return s[0]), [0, 1, 2, 3])
	_t.check("%d Hz: the light only ever goes down, to nothing" % rate, is_equal_approx(worst, 1.0) and is_zero_approx(rest.red()), "%.3f %.3f" % [worst, rest.red()])
	_t.check("%d Hz: the hands stand still and the sky is back" % rate, is_zero_approx(rest.turning()) and is_equal_approx(rest.sky(), 1.0))
	_t.check("%d Hz: the silence is over once the second pair has been heard out" % rate, absf(over - (MindRest.BEATS[1] + MindRest.HEARD_OUT)) <= 1.5 / rate, "%.2f s" % over)
	_t.eq("%d Hz: something below beats three times" % rate, beats, MindRest.BEATS.map(func(at): return snappedf(at, 0.05)))
	var even: float = MindRest.BEATS[1] - MindRest.BEATS[0]
	_t.check("the third beat is far too late, and the lights drop where it was due",
		is_equal_approx(MindRest.DUE, MindRest.BEATS[1] + even) and MindRest.BEATS[2] - MindRest.BEATS[1] >= 1.8 * even)
	rest.begin([1.2, 1.9, 2.6, 3.3] as Array[float])
	_t.eq("%d Hz: the gloves land on the band's stops" % rate, rest.lands, [1.2, 1.9, 2.6, 3.3])


func _fall(game, mod) -> void:
	var player = game.player
	var hub: Vector3 = mod.pad.global_position
	# A roll along the way the camera looks, past the machine and the post, for as long as the floor is.
	var ahead: Vector3 = mod.looking()
	var from := ahead.cross(Vector3.UP) * 20.0 - ahead * 26.0
	player.reset_to(mod.drop_point(hub.x + from.x, hub.z + from.z, game.tuning.RADIUS), ahead * 8.0)
	player.source.hold = {"move": Vector2(0.0, 1.0)}
	var seconds := 0.0
	var tick := 1.0 / Engine.physics_ticks_per_second
	var slowest := INF
	var landed := []
	var reds := []
	mod.gloves.landed.connect(func(_at: Vector3): landed.append(snappedf(mod.rest.clock, 0.01)); reds.append(snappedf(mod.rest.red(), 0.01)))
	var lands := []
	var bright: Array[float] = []
	game.ctx.lamps.changed.connect(func(share: float): bright.append(share if bright.size() > 0 else mod.rest.clock))
	_t.eq("the lamps of the run burn full while the gloves come down", game.ctx.lamps.share(), 1.0)
	var held := 0.0
	var wind := 0.0
	var held_until := 0.0
	var blows := []
	var strengths := []
	game.ctx.deep_beat.struck.connect(func(_blow: int, beat: Dictionary): strengths.append(beat["strength"]))
	var hops := [0.0]
	var stirred := [0.0]
	mod.below.blow.connect(func(_strong: bool): blows.append(snappedf(mod.rest.clock, 0.05)); stirred[0] = maxf(stirred[0], player.planar_velocity().length()))
	var way: Vector3 = Vector3.ZERO
	var clear := INF
	var offered := false
	var faced := 0.0
	var stood := []
	var after := []
	while game.flow.state_name() == "victory" and seconds < 26.0:
		await physics_frame
		seconds += tick
		if game.flow.hands_on():
			lands = mod.rest.lands.duplicate()
		var out: Vector3 = player.shown_position() - hub
		if seconds > 0.2 and game.flow.hands_on() and Vector2(out.x, out.z).length() < MindRoom.FLOOR_R - 2.0:
			slowest = minf(slowest, player.planar_velocity().length())
		if mod.rest.on() and mod.rest.turning() <= 0.0 and mod.rest.clock < MindRest.LATEST:
			if stood.is_empty():
				faced = mod.hands.ways()[0].dot((player.shown_position() - hub + mod.looking() * 20.0).normalized())
			stood.append(mod.hands.ways()[0])
		if mod.rest.offering() and after.is_empty():
			after = [mod.hands.visible, mod.room.lit()]
		if mod.rest.offering() and held == 0.0:
			held = seconds
		if mod.rest.offering() and game.flow.hands_on():
			clear = minf(clear, _off_the_sight(mod, mod.gloves.held_out().global_position))
			offered = _in_picture(mod, mod.gloves.held_out().global_position)
		if mod.rest.clock > MindRest.BEATS[0]:
			hops[0] = maxf(hops[0], mod.below.highest_hop())
		if wind == 0.0 and game.audio().weather_bed() == mod.WIND:
			wind = mod.rest.clock
		if game.flow.hands_on():
			held_until = seconds
			way = player.planar_velocity()
	print("mind rest: landed %s, red %s, held out %.2f, ball's own until %.2f, over at %.2f, slowest %.1f, last way %s" % [landed, reds, held, held_until, seconds, slowest, way])
	_t.check("the lamps of the run go down where the third beat is due, and stay there", not bright.is_empty()
		and absf(bright[0] - MindRest.DUE) < 0.05 and is_equal_approx(game.ctx.lamps.share(), MindRest.NOTCH), "%s" % [bright])
	_t.check("the shadow of the clock's hand stops in front of the player", faced > 0.9, "%.2f" % faced)
	_t.check("and stands still from then on", stood.size() > 60 and stood.all(func(way): return way.is_equal_approx(stood[0])), "%d ticks" % stood.size())
	_t.check("it is gone when the day is back, and the cabinets stay dark", after.size() == 2 and not after[0] and after[1] < 0.35, "%s" % [after])
	_t.eq("four gloves come down", landed.size(), 4)
	_t.check("the last glove and its tail leave three seconds of silence before the first beat", lands[-1] <= MindRest.LATEST and MindRest.LATEST + MindRest.TAIL + MindRest.SILENCE <= MindRest.BEATS[0], "%s" % [lands])
	_t.eq("six blows come from below, each pair long and short", blows.size(), 6)
	_t.eq("the late pair is the softer one", strengths, [1.0, 1.0, 1.0, 1.0, 0.7, 0.7])
	for k in blows.size():
		var due: float = MindRest.BEATS[k / 2] + DeepBeat.GAP_S * (k % 2)
		_t.check("blow %d falls when it is due" % (k + 1), absf(blows[k] - due) < 0.08, "%.2f for %.2f s" % [blows[k], due])
	_t.check("what lies on the floor hops half a metre", hops[0] > 0.4 and hops[0] < 1.5, "%.2f m" % hops[0])
	_t.check("the wind comes back only when the last glove is held out", wind >= MindRest.OFFER_AT and wind < MindRest.OFFER_AT + 0.3, "%.2f s" % wind)
	for k in range(1, landed.size()):
		_t.check("glove %d lands well after the one before" % k, landed[k] - landed[k - 1] > 0.5, "%s" % [landed])
	_t.check("the whole of it takes 14 to 20 s", seconds >= 14.0 and seconds <= 20.0, "%.2f s" % seconds)
	_t.check("the ball is the player's until the victory is shown", held_until >= seconds - 0.4, "%.2f of %.2f s" % [held_until, seconds])
	_t.check("and is never stopped on the open floor", slowest > 5.0, "%.1f m/s" % slowest)
	_t.check("the last glove never comes between the player's eyes and the ball", clear > GLOVE_R, "%.1f m" % clear)
	_t.check("and is in the picture at the end", offered)
	_t.check("the last glove is held out for a second or more", held > 0.0 and held_until - held >= 1.0, "%.2f to %.2f s" % [held, held_until])


# A player who drives on into the wall still has every glove come down in the picture.
func _at_the_wall(game, mod) -> void:
	var player = game.player
	var hub: Vector3 = mod.pad.global_position
	var ahead: Vector3 = mod.looking()
	var from := ahead * 20.0
	player.reset_to(mod.drop_point(hub.x + from.x, hub.z + from.z, game.tuning.RADIUS), ahead * 14.0)
	player.source.hold = {"move": Vector2(0.0, 1.0)}
	var seen := []
	mod.gloves.landed.connect(func(at: Vector3): seen.append(_in_picture(mod, at)))
	var offered := false
	var clear := INF
	var ticks := 0
	while game.flow.state_name() == "victory" and ticks < 2340:
		await physics_frame
		ticks += 1
		if game.flow.hands_on() and mod.rest.offering():
			offered = _in_picture(mod, mod.gloves.held_out().global_position)
			clear = minf(clear, _off_the_sight(mod, mod.gloves.held_out().global_position))
	_t.check("at the wall, the last glove never comes between the player's eyes and the ball", clear > GLOVE_R, "%.1f m" % clear)
	_t.eq("at the wall, the falling gloves land in the picture", seen.slice(0, 3), [true, true, true])
	_t.check("at the wall, the held out glove ends up in the picture", offered)


# How far a place is from the line between the camera and the ball.
func _off_the_sight(mod, at: Vector3) -> float:
	var eye: Vector3 = mod.get_viewport().get_camera_3d().global_position
	return at.distance_to(Geometry3D.get_closest_point_to_segment(at, eye, mod.ctx.player.shown_position()))


func _in_picture(mod, at: Vector3) -> bool:
	var eye: Camera3D = mod.get_viewport().get_camera_3d()
	return eye.is_position_in_frustum(at + Vector3.UP * 1.75)
