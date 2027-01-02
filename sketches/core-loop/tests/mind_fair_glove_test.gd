# smoke: solo timeout=1200s
# PLANT --plant-old-aim -> [is never in a mark and never hit]
# PLANT --plant-arrows-stay -> [no arrow points in through the red]
extends SceneTree

# From the moment the Mind opens, a ball that does as mark and text ask is in no red mark and is not hit, whichever way in
# is free: straight in, over a ramp, or in between two ramps. The glove strikes where the ball should not go. The hand
# still aims at the ball in every phase with a beat.
#
# `--hz=60` runs one clock alone.
#
# Evidence limit: the ball is put on its line every tick, at the speed of a normal roll, and stops short of the machine.
# That a real roll gets there is mind_roll_in_test.gd's. Headless.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Mind := preload("res://src/boss/mind.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const WrongWay := preload("res://src/boss/mind_wrong_way.gd")
const T := preload("res://tests/support/t.gd")

const BEARINGS := 16
const ROUND_R := 25.0
const SPEED := 16.0
# At the hand's mark the ball is so far round from where it is when the Mind opens: it has dodged.
const DODGED := deg_to_rad(16.0)
const ENDS_R := 4.6
const KINDS := [[1, ""], [2, MindGuard.SIDES], [2, MindGuard.TOP], [3, ""]]

var _t := T.new("mind_fair_glove_test")
var _game
var _mind
var _old := OS.get_cmdline_user_args().has("--plant-old-aim")


func _initialize() -> void:
	seed(1)
	_everywhere()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


# Every place in the room and both ways round: the strike keeps clear of every way in that is asked for.
func _everywhere() -> void:
	var ramps: Array[Vector2] = []
	for k in 4:
		ramps.append(Vector2.RIGHT.rotated(TAU * (k + 0.5) / 4.0))
	for cover: String in ["", MindGuard.SIDES, MindGuard.TOP]:
		var close := []
		var none := []
		var far := 0.0
		for i in 720:
			for r: float in [8.0, 12.0, 16.0, 20.0, 22.0, 25.0, 30.0, 35.0]:
				var ball := Vector2.RIGHT.rotated(TAU * i / 720.0) * r
				for turn: float in [-1.6, -0.8, -0.2, 0.0, 0.2, 0.8, 1.6]:
					var hit := WrongWay.strike(cover, ball, ball.rotated(turn), ramps)
					if hit.is_empty():
						none.append([i, r])
						continue
					far = maxf(far, absf(ball.angle_to(hit["way"])))
					for line in WrongWay.ways_in(cover, ball, ramps):
						if WrongWay.apart(line, hit["way"] * hit["near"], hit["way"] * hit["far"]) < WrongWay.CLEAR:
							close.append([i, r, turn])
		_t.check("cover '%s': from anywhere the glove finds a place off the way in" % cover, close.is_empty() and none.is_empty(),
			"%d too close, first %s; %d without, first %s; at most %.0f degrees round" % [close.size(), close.slice(0, 3), none.size(), none.slice(0, 3), rad_to_deg(far)])


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mind = Harness.module(_game, 3)
	var clocks := [60, 90, 120]
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			clocks = [int(word.trim_prefix("--hz="))]
	for hz: int in clocks:
		Engine.physics_ticks_per_second = hz
		for kind: Array in KINDS:
			await _kind(kind[0], kind[1], hz)
	_game.free()
	quit(_t.verdict())


func _kind(phase: int, cover: String, hz: int) -> void:
	_mind.jump_to_phase(phase)
	# The first opening of the second phase has no glove, and its ramps rise first.
	if phase == 2:
		await _opening(0.0, cover)
		while _mind.room.ramps().is_empty():
			await physics_frame
	var bad := []
	var struck := 0
	var aimed := 0
	var crossed := 0
	for k in BEARINGS:
		var told := await _opening(TAU * k / BEARINGS, cover)
		struck += int(told["glove"])
		aimed += int(told["aimed"])
		crossed += int(told["crossed"])
		if told["in"] > 0 or told["hit"] > 0:
			bad.append([k, told["in"], told["hit"], told["where"]])
	var name := "phase %d, cover '%s', %d Hz" % [phase, cover, hz]
	_t.check("%s: a ball that does as asked is never in a mark and never hit" % name, bad.is_empty(), "%d of %d, first %s" % [bad.size(), BEARINGS, bad.slice(0, 3)])
	_t.check("%s: no arrow points in through the red" % name, crossed == 0, "in %d of %d" % [crossed, BEARINGS])
	_t.check("%s: the hand aims at the ball" % name, aimed == BEARINGS, "%d of %d" % [aimed, BEARINGS])
	_t.check("%s: the glove %s" % [name, "strikes" if phase > 1 else "stays out"], struck == (BEARINGS if phase > 1 else 0), "%d of %d" % [struck, BEARINGS])


# One cycle from just before the hand's mark until every strike of its opening is over.
func _opening(bearing: float, cover: String) -> Dictionary:
	var told := {"in": 0, "hit": 0, "glove": false, "aimed": false, "crossed": false, "where": ""}
	var out := Vector2.RIGHT.rotated(bearing)
	# The ball here dodges as an ordinary hand is marked. The big one would still follow it.
	_mind.big_blow = BigBlow.new()
	while not _mind.beat.running or not _mind.attacks.is_empty() or _mind.guard_open():
		_put(out * ROUND_R, Vector2.ZERO)
		await physics_frame
	_mind.guard.start_piece()
	_mind.guard.cover = cover
	_mind.guard.gloves = 2 if _mind.phase == 2 else 1
	_mind.beat.position = Mind.MARK - 0.1
	var hits: int = _mind.landings.size()
	while _mind.attacks.is_empty():
		_put(out.rotated(DODGED) * ROUND_R, Vector2.ZERO)
		await physics_frame
	var hand = _mind.attacks[0]["hazards"][0]
	told["aimed"] = hand.contains(_game.player.ball_position())
	while not _mind.guard_open():
		_put(out * ROUND_R, out.orthogonal() * SPEED)
		await physics_frame
	var line := WrongWay.ways_in(cover, out * ROUND_R, _mind.room.ramps())[0]
	var gone := 0.0
	while _mind.guard_open() and (gone < 1.0 or not _mind.attacks.is_empty()):
		gone += SPEED / Engine.physics_ticks_per_second
		var at := _along(line, gone)
		_put(at, (_along(line, gone + 0.5) - at).normalized() * SPEED)
		await physics_frame
		for attack: Dictionary in _mind.attacks:
			var h = attack["hazards"][0]
			if attack["family"] == "plate":
				if _old and not told["glove"]:
					var hub: Vector3 = _mind.room.global_position
					var ball: Vector3 = _game.player.ball_position()
					h.centre = Vector3(hub.x, h.centre.y, hub.z)
					h.heading = Mind.way_ahead(hub, ball, ball)
					h.length = Mind.MindAttacks.SLAP_REACH
				told["glove"] = true
				for arrow: Node3D in _mind.gloves.side_arrows():
					var lit := arrow.is_visible_in_tree() or OS.get_cmdline_user_args().has("--plant-arrows-stay")
					told["crossed"] = told["crossed"] or lit and h.contains(Vector3(arrow.global_position.x, h.centre.y, arrow.global_position.z))
			if h.contains(_game.player.ball_position()):
				told["in"] += 1
				told["where"] = "%s at %s" % [attack["family"], at.snappedf(0.1)]
	told["hit"] = _mind.landings.size() - hits
	return told


# The place `gone` metres along the line. It ends short of the machine.
func _along(line: PackedVector2Array, gone: float) -> Vector2:
	for i in line.size() - 1:
		var long := line[i].distance_to(line[i + 1])
		if gone <= long:
			var at := line[i].move_toward(line[i + 1], gone)
			return at if at.length() >= ENDS_R else at.normalized() * ENDS_R
		gone -= long
	return line[-1].normalized() * ENDS_R


func _put(at: Vector2, going: Vector2) -> void:
	var hub: Vector3 = _mind.room.global_position
	var x := hub.x + at.x
	var z := hub.z + at.y
	_game.player.reset_to(Vector3(x, _mind.room.surface(x, z) + _game.tuning.RADIUS, z), Vector3(going.x, 0.0, going.y))
