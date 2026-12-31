# smoke: solo fixed-fps=90 timeout=360s
extends SceneTree

# What you see is what you hit. The real ball flies through and beside a dressed Warden from eight sides at 14, 24 and
# 30 m/s. Every tick compares it with the drawn mesh: half a metre into the picture must be a contact, half a metre
# clear of it must not. `-- hz=60` runs another clock, `-- only=spires` one Warden, `-- speed=24` one speed without the
# slow rolls and the rams, `-- speed=0` those alone, `-- drum` puts the old drum back.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Warden := preload("res://src/combat/warden.gd")
const Solid := preload("res://src/combat/warden_solid.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Picture := preload("res://tests/support/picture_body.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")

# One Warden to a file, in the order of CASES.
const FILES := ["warden_solid_test", "warden_solid_spires_test", "warden_solid_headframe_test", "warden_solid_sinkhole_test"]
const SLACK := 0.5
const OUT := 16.0
const SPEEDS := [14.0, 24.0, 30.0]
const HOOK_SPEED := 24.0
const HOOK_OUT := 13.0
# `low` and `high` bound the aimed heights from the Warden's centre. `down` is the height of a ball on the ground below
# a Warden who came down to it, `line` that of a ball before it swings through on the hook. `lost` pieces are gone.
# `stands` is his centre's height with his feet on the ground, and marks a Warden a ball at speed rolls through.
# The Pit's hive is aimed at up to its crown: the neck above it stands in the lid of the cage and is not solid.
const CASES := [
	{"family": "mind", "stage": 5, "mounting": "under_island", "low": -9.5, "high": 3.5, "down": -8.0, "line": -5.0},
	{"family": "mind", "stage": 6, "mounting": "spires", "low": -2.5, "high": 8.5, "line": 1.0},
	{"family": "swarm", "stage": 3, "mounting": "headframe", "low": -2.0, "high": 6.4, "line": 1.0, "stands": 1.6, "lost": 3},
	{"family": "swarm", "stage": 4, "mounting": "sinkhole", "low": -2.0, "high": 8.5, "line": 1.0, "stands": 1.6},
]
const RAMS := [20.0, 30.0]
const AFTER_SPEED := 14.0
# In its own fight the hive weighs so little that a ball at speed rolls right through it.
const LIGHT := 0.1
const SIDES := [0.0, -1.6, 2.4, -3.4, 4.6]

var _t := T.new(Shares.suite(self))
var _game
var _player
var _drum := false
var _speeds: Array = SPEEDS
var _rolls := true
var _ended := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	var share := Shares.mine(self, FILES)
	var only: String = CASES[share].mounting
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("hz="))
		elif arg.begins_with("only="):
			only = arg.trim_prefix("only=")
		elif arg.begins_with("speed="):
			var speed := float(arg.trim_prefix("speed="))
			_speeds = [speed] if speed > 0.0 else []
			_rolls = speed <= 0.0
		_drum = _drum or arg == "drum"
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	# The Wardens stand near the park's beacon. With a Warden of its own that is kept out, the park cannot be won by a ball
	# that flies about there for half a minute, and then go on to the next stage and take everything here along.
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _ticks(0.4)
	_game.flow.hold_warden()
	_t.check("the park stays as it is", _game.flow.warden_held())
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()
	await _ticks(0.1)
	_check_lid()
	if share == 0:
		_t.eq("every Warden has its file", [FILES.size(), Shares.missing(FILES)], [CASES.size(), []])
	for case in CASES:
		if only == case.mounting:
			# The rolls come first. The flights take minutes, and a Warden set up after them has vanished half way.
			var parts := int(_rolls) + 2 * int(_rolls and case.has("stands")) + int(not _speeds.is_empty())
			_ended = 0
			if _rolls:
				await _roll(case)
				if case.has("stands"):
					await _ram(case)
					await _beaten(case)
			if not _speeds.is_empty():
				await _fly(case)
			_t.eq(case.mounting + ": every part ran to its end", _ended, parts)
	_t.eq("the park has not gone on", [_game.run.stage, _game.flow.state_name()], [1, "stage"])
	_game.free()
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


func _ticks(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame


# In the Pit he waits with his feet a full lift under the deck. A ball feels a body this far below the ground it rolls on.
func _check_lid() -> void:
	var row: Array = Solid.ROWS.headframe[0]
	var crown := -INF
	for ring: Vector2 in row[2]:
		crown = maxf(crown, ring.y)
	var room := Hoist.LEVEL - crown
	_t.check("headframe: a ball on the lid does not touch him in the shaft", room > PlayerBall.BOW_REACH, "%.2f m" % room)


func _spawn(case: Dictionary, up: float) -> Node3D:
	var warden = Warden.new()
	_game.ctx.root.add_child(warden)
	var at := _flattest()
	var spec: Dictionary = _game.ctx.spawner.fleet.dress("warden", {"family": case.family, "stage": case.stage, "plating": 90.0,
		"hp": 9999.0, "reach": 0.5})
	spec.merge({"harpoon_anchor": true, "family": case.family, "mounting": case.mounting, "variant": "", "park_landmark": true,
		"anchor": [at.x, _game.ctx.terrain.height(at.x, at.z) + up, at.z]}, true)
	# Without a fleet the hive calls no guards, who would stand in the ball's way.
	if case.family == "swarm":
		spec.erase("fleet")
	warden.setup(_player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0, spec)
	# A fight may let the ball through him on purpose. His shapes are what is measured here.
	_player.body().remove_collision_exception_with(warden)
	return warden


# A slope would hold a slow ball against him all by itself.
func _flattest() -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for x in range(-120, 121, 12):
		for z in range(-120, 121, 12):
			var low := INF
			var high := -INF
			for k in 9:
				var p := Vector3(x, 0.0, z) + (Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * 8.0 if k < 8 else Vector3.ZERO)
				var h: float = _game.ctx.terrain.height(p.x, p.z)
				low = minf(low, h)
				high = maxf(high, h)
			if high - low < least:
				least = high - low
				best = Vector3(x, 0.0, z)
	_t.check("there is flat ground for the slow rolls", least < 0.5, "%.2f m at %s" % [least, best])
	return best


func _fly(case: Dictionary) -> void:
	var warden := _spawn(case, 45.0)
	await _ticks(0.2)
	if _drum:
		warden.wear_solid(null)
	if case.has("lost"):
		warden.posture_model().chunks -= case.lost
		await _ticks(1.5)
	var picture := Picture.new(warden.get_node("HeroWarden"), _game.ctx.root)
	_t.check(case.mounting + ": the drawn body was read", picture.size() > 10, str(picture.size()))
	if case.has("down"):
		await _reach(case, warden, picture)
	var missed := []
	var beside := []
	var met := 0
	var clear := 0
	var turn := 0
	for speed: float in _speeds:
		for k in 8:
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			for i in SIDES.size():
				turn += 1
				var height := lerpf(case.low, case.high, fmod(turn * 0.618034, 1.0))
				var got := await _pass(warden, picture, out, speed, SIDES[i], height)
				var label := "%d m/s from %d deg, %.1f m aside, %.1f m high: %s" % [speed, k * 45, SIDES[i], height, got]
				met += int(got.met)
				clear += int(not got.met and not got.deep)
				if got.deep and not got.met:
					missed.append(label)
				if got.met and not got.close:
					beside.append(label)
	if HOOK_SPEED in _speeds:
		# One whose fight says when he lies open takes no hook before a rope is cut, and shuts again when he is hit.
		var opens: bool = warden.mount_driver.has_method("draws_hook")
		if opens:
			var early := 0
			for k in 8:
				early += int(await _latch(warden, Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0), case.line))
			_t.eq(case.mounting + ": the hook does not take him before a rope is cut", early, 0)
		var hooked := 0
		for k in 8:
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			if opens:
				picture.free_all()
				warden.free()
				warden = _spawn(case, 45.0)
				await _ticks(0.2)
				if _drum:
					warden.wear_solid(null)
				picture = Picture.new(warden.get_node("HeroWarden"), _game.ctx.root)
			if not await _latch(warden, out, case.line, opens):
				continue
			hooked += 1
			_player.body().set_velocity_now(-out * HOOK_SPEED)
			var got := await _watch(warden, picture, 2.0 * OUT / HOOK_SPEED)
			var label := "on the hook at %d m/s from %d deg: %s" % [HOOK_SPEED, k * 45, got]
			print("  " + label)
			if got.deep and not got.met:
				missed.append(label)
			if got.met and not got.close:
				beside.append(label)
			_player.source.hold = {}
		_t.check(case.mounting + ": the hook held for its passes", hooked >= 6, "%d of 8" % hooked)
	print("%s at %d Hz: %d passes, %d contacts, %d clear, %d through the picture without a contact, %d contacts beside it" % [case.mounting,
		Engine.physics_ticks_per_second, turn, met, clear, missed.size(), beside.size()])
	_t.check(case.mounting + ": no pass through the picture without a contact", missed.is_empty(), "\n  ".join(missed.slice(0, 12)))
	_t.check(case.mounting + ": no contact beside the picture", beside.is_empty(), "\n  ".join(beside.slice(0, 12)))
	_t.check(case.mounting + ": both kinds of pass were flown", met >= 6 * _speeds.size() and clear >= 3 * _speeds.size(), "%d met, %d clear" % [met, clear])
	picture.free_all()
	_ended += int(is_instance_valid(warden))
	warden.queue_free()
	await _ticks(0.1)


# Where a ball that comes along the ground first meets the drawn body, and where its own surface is 13 m from his middle.
func _reach(case: Dictionary, warden, picture: Picture) -> void:
	var radius: float = _player.tuning.RADIUS
	for height: float in [case.down, case.down + 4.0, 0.0, 2.0]:
		var first := []
		for k in 8:
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			_player.reset_to(warden.global_position + out * OUT + Vector3.UP * height)
			await _ticks(0.05)
			picture.follow()
			var far := OUT
			while far > 0.0 and not picture.near(warden.global_position + out * far + Vector3.UP * height, radius):
				far -= 0.1
			first.append(snappedf(far, 0.1))
		print("%s: ball centre %.1f m from his middle in height meets the drawn body at %s m from his axis, his 13 m rule at %.1f m" % [
			case.mounting, height, first, sqrt(pow(13.0 + radius, 2.0) - height * height)])


func _pass(warden, picture: Picture, out: Vector3, speed: float, side: float, height: float) -> Dictionary:
	warden.posture_model().step(99.0)
	var fall := 0.5 * float(ProjectSettings.get_setting("physics/3d/default_gravity")) * pow(OUT / speed, 2.0)
	var aim: Vector3 = warden.global_position + out.cross(Vector3.UP) * side + Vector3.UP * height
	_player.reset_to(aim + out * OUT + Vector3.UP * fall, -out * speed)
	return await _watch(warden, picture, 1.6 * OUT / speed)


# The ball hangs still beside him, aims at his nearest hold and shoots the hook.
func _latch(warden, out: Vector3, line: float, cut := false) -> bool:
	var from: Vector3 = warden.global_position + out * HOOK_OUT + Vector3.UP * line
	var kit = _player.kit
	_player.source.hold = {}
	for i in roundi(0.5 * Engine.physics_ticks_per_second):
		_player.reset_to(from)
		var holds: Array = warden.hardpoints.map(func(p): return warden.global_position + p)
		holds.sort_custom(func(a, b): return a.distance_squared_to(from) < b.distance_squared_to(from))
		var way: Vector3 = (holds[0] - _game.camera.aim_origin()).normalized()
		_game.camera.yaw = atan2(-way.x, -way.z)
		_game.camera.pitch = clampf(asin(way.y), -1.25, 0.55)
		await physics_frame
	if cut:
		# He stays in his place for a moment before he comes down.
		warden.mount_driver.gone[0] = true
		await physics_frame
	_player.source.hold = {"harpoon_held": true}
	_player.source.press = {"harpoon_pressed": true}
	for i in roundi(0.8 * Engine.physics_ticks_per_second):
		await physics_frame
		if kit.hooked and kit.anchor_body == warden:
			return true
	return false


# The ball learns of a contact after the tick, when it has bounced and he has moved on. So the picture may be near at
# either end of that tick.
func _watch(warden, picture: Picture, seconds: float) -> Dictionary:
	var got := {"met": false, "deep": false, "close": false}
	var was_near := false
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		picture.follow()
		var ball: Vector3 = _player.body().global_position
		var is_near := picture.near(ball, _player.tuning.RADIUS + SLACK)
		if _player.body().touching(warden):
			got.met = true
			got.close = is_near or was_near
			if not got.close:
				var gap := SLACK
				while gap < 5.0 and not picture.near(ball, _player.tuning.RADIUS + gap):
					gap += 0.1
				got.merge({"gap": gap, "ball": (ball - warden.global_position).snappedf(0.1), "speed": warden.mount_velocity.length(),
					"phase": warden.mount_driver.get("phase"), "tick": i})
			return got
		was_near = is_near
		got.deep = got.deep or picture.near(ball, _player.tuning.RADIUS - SLACK)
	return got


# At speed the ball rams him and rolls on through, its way and its speed kept. One ram lasts 0.3 s, so a ball that needs
# longer to pass him counts again. The old drum sets how often: the body that is drawn must not count more.
func _ram(case: Dictionary) -> void:
	var plain := await _rams(case, true)
	var drawn := await _rams(case, _drum)
	var wrong := []
	for i in drawn.size():
		var run: Dictionary = drawn[i]
		var most: int = plain[i].hits.size()
		var rams: bool = run.hits.all(func(kind): return kind == "ram") and run.hits.size() in range(1, most + 1)
		if not rams or run.slowest < run.speed * 0.9 or run.past < 5.0:
			wrong.append("%d m/s from %d deg: hits %s, the drum counts %d, slowest %.1f, came %.1f m past him" % [run.speed, run.deg,
				run.hits, most, run.slowest, run.past])
	var count := func(runs: Array) -> Array: return runs.map(func(run): return run.hits.size())
	print("%s at %d Hz: %d rams at speed, %d went wrong; counted %s, on the drum %s" % [case.mounting, Engine.physics_ticks_per_second,
		drawn.size(), wrong.size(), count.call(drawn), count.call(plain)])
	_t.check(case.mounting + ": a ball at speed rams him no more often than the drum and rolls on through",
		wrong.is_empty() and drawn.size() == RAMS.size() * 8, "\n  ".join(wrong))
	_ended += 1


func _rams(case: Dictionary, drum: bool) -> Array:
	var warden := _spawn(case, case.stands)
	await _ticks(0.2)
	if drum:
		warden.wear_solid(null)
	else:
		await _check_spark(case, warden)
	warden.weight = LIGHT
	var hits := []
	var count := func(enemy: Node3D, kind: String, _force: float) -> void:
		if enemy == warden:
			hits.append(kind)
	_player.struck.connect(count)
	var runs := []
	for speed: float in RAMS:
		for k in 8:
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			var from: Vector3 = warden.global_position + out * 9.0
			warden.posture_model().step(99.0)
			hits.clear()
			_player.source.hold = {"move": Vector2(0, 1)}
			_game.camera.snap(-out)
			_player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), -out * speed)
			var slowest := INF
			for i in roundi(18.0 / speed * Engine.physics_ticks_per_second):
				await physics_frame
				slowest = minf(slowest, -out.dot(_player.body().linear_velocity))
			runs.append({"speed": speed, "deg": k * 45, "hits": hits.duplicate(), "slowest": slowest,
				"past": -out.dot(_player.shown_position() - warden.global_position)})
	_player.struck.disconnect(count)
	_player.source.hold = {}
	warden.queue_free()
	await _ticks(0.1)
	return runs


# Beaten, he is a picture that lies there and nothing more: a ball rolls through where he stood and keeps its way and speed.
func _beaten(case: Dictionary) -> void:
	var warden := _spawn(case, case.stands)
	await _ticks(0.2)
	var body: Node3D = warden.get_node("HeroWarden")
	var stood: Vector3 = warden.global_position
	warden.give_out()
	await _ticks(1.0)
	_t.check(case.mounting + ": beaten, he is gone and his picture lies there", not is_instance_valid(warden) and is_instance_valid(body)
		and body.is_visible_in_tree())
	var wrong := []
	for k in 4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 4.0)
		_player.source.hold = {"move": Vector2(0, 1)}
		_game.camera.snap(-out)
		_player.reset_to(_game.ctx.terrain.drop_point(stood.x + out.x * 9.0, stood.z + out.z * 9.0, 1.05), -out * AFTER_SPEED)
		var slowest := INF
		for i in roundi(18.0 / AFTER_SPEED * Engine.physics_ticks_per_second):
			await physics_frame
			slowest = minf(slowest, -out.dot(_player.body().linear_velocity))
		var way: Vector3 = _player.shown_position() - stood
		if slowest < AFTER_SPEED * 0.9 or absf(way.dot(out.cross(Vector3.UP))) > 1.0:
			wrong.append("from %d deg: slowest %.1f, ended %s from where he stood" % [k * 90, slowest, way.snappedf(0.1)])
	_player.source.hold = {}
	_t.check(case.mounting + ": nothing unseen is left of a beaten Warden", wrong.is_empty(), "\n  ".join(wrong))
	_ended += 1


# A blow lights up on his picture, on the side it came from.
func _check_spark(case: Dictionary, warden) -> void:
	var picture := Picture.new(warden.get_node("HeroWarden"), _game.ctx.root)
	await _ticks(0.1)
	picture.follow()
	var off := []
	for k in 8:
		for height: float in [case.low, 1.0, case.high]:
			var from: Vector3 = warden.global_position + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * 6.0 + Vector3.UP * height
			var spark: Vector3 = warden.struck_point(from)
			if spark.is_equal_approx(from) or not picture.near(spark, SLACK):
				off.append("%d deg, %.1f m high: %s" % [k * 45, height, (spark - warden.global_position).snappedf(0.1)])
	_t.check(case.mounting + ": a blow lights up on his picture", off.is_empty(), "\n  ".join(off))
	picture.free_all()


# The lowest part hangs a hand above the ground. A slow ball rolls in, bounces off or passes, and wherever that leaves it
# the pilot can steer away from him. He turns to face the ball, so the way it came may be shut.
func _roll(case: Dictionary) -> void:
	var warden := _spawn(case, case.get("stands", 0.4 - case.low))
	await _ticks(0.2)
	var stuck := []
	for k in 8:
		var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
		var from: Vector3 = warden.global_position + out * 6.0
		_player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), -out * 5.0)
		_player.source.hold = {"move": Vector2(0, 1)}
		_game.camera.snap(-out)
		await _ticks(1.5)
		var at: Vector3 = _player.shown_position()
		_game.camera.snap(((at - warden.global_position) * Vector3(1.0, 0.0, 1.0)).normalized())
		var went := 0.0
		var touched := 0
		var track := []
		for i in roundi(1.5 * Engine.physics_ticks_per_second):
			await physics_frame
			var ball: Vector3 = _player.shown_position()
			went = maxf(went, ball.distance_to(at))
			touched += int(_player.body().touching(warden))
			if i % (Engine.physics_ticks_per_second / 5) == 0:
				track.append([(ball - warden.global_position).snappedf(0.1), snappedf(_player.body().linear_velocity.length(), 0.1)])
		if went < 2.0:
			stuck.append("%d deg went %.2f m, %d ticks in contact, %s" % [k * 45, went, touched, track])
	_player.source.hold = {}
	_t.check(case.mounting + ": a slow ball rolls in under him and gets away", stuck.is_empty(), str(stuck))
	_ended += int(is_instance_valid(warden))
	warden.queue_free()
	await _ticks(0.1)
