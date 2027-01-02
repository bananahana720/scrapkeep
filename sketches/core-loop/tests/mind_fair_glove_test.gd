# smoke: solo fixed-fps=15 timeout=1200s
# PLANT --plant-old-aim -> [is never in a mark and never hit]
# PLANT --plant-arrows-stay -> [no arrow points in through the red]
# PLANT --plant-wide-stays -> [the big hand leaves the way in free]
# guards: src/boss/mind.gd _open _step_attacks
extends SceneTree

# From the moment the Mind opens, a ball that does as mark and text ask is in no red mark and is not hit, whichever way in
# is free: straight in, over a ramp, or in between two ramps. The glove strikes where the ball should not go. The hand
# still aims at the ball in every phase with a beat.
#
# The big hand is wider and follows the ball for a count longer. The ball dodges once it stands still: from afar, to just
# beside it, where only the extra width lies over the way in, and a little further round, from where the way in runs into
# the lane only close to the machine. One clock is enough for it.
#
# `--hz=60` runs one clock alone, `--big` the big hand alone.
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
# The big hand: so many places all round, no two alike to the four ramps.
const BIG_BEARINGS := 3
# Just beside it the ball starts this near, this far off the edge, and would be in the lane this soon.
const BESIDE_R := Vector2(7.0, 26.0)
const AFAR := "from afar"
const BESIDE := "beside it"
const FURTHER := "further round"
const OFF_EDGE := 0.35
const SOON := 0.15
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
	Engine.physics_ticks_per_second = clocks[0]
	for kind: Array in KINDS:
		await _big_kind(kind[0], kind[1], clocks[0])
	if OS.get_cmdline_user_args().has("--big"):
		clocks = []
	for hz: int in clocks:
		Engine.physics_ticks_per_second = hz
		for kind: Array in KINDS:
			await _kind(kind[0], kind[1], hz)
	_game.free()
	quit(_t.verdict())


func _begin(phase: int, cover: String) -> void:
	_mind.jump_to_phase(phase)
	# The first opening of the second phase has no glove, and its ramps rise first.
	if phase == 2:
		await _opening(0.0, cover)
		while _mind.room.ramps().is_empty():
			await physics_frame


func _big_kind(phase: int, cover: String, hz: int) -> void:
	await _begin(phase, cover)
	# Straight in from afar never comes near the lane while it burns. Over the ramps nothing runs into it close to the machine.
	var places := [BESIDE, FURTHER]
	if cover != "":
		places = [AFAR, BESIDE] if cover == MindGuard.SIDES else [AFAR, BESIDE, FURTHER]
	for place: String in places:
		var bad := []
		var big := 0
		var beside := 0
		for k in BIG_BEARINGS:
			var told := await _opening(TAU * k / BIG_BEARINGS, cover, true, place)
			big += int(told["big"] and told["aimed"])
			beside += int(told["beside"])
			if told["in"] > 0 or told["hit"] > 0:
				bad.append([k, told["in"], told["hit"], told["where"]])
		var name := "phase %d, cover '%s', %d Hz, %s" % [phase, cover, hz, place]
		var _ok1: bool = _t.check("%s: the big hand leaves the way in free" % name, bad.is_empty(), "%d of %d hit or in a mark, first %s" % [bad.size(), BIG_BEARINGS, bad.slice(0, 3)])
		var _ok2: bool = _t.check("%s: it is the big hand, and it aimed at the ball" % name, big == BIG_BEARINGS, "%d of %d" % [big, BIG_BEARINGS])
		if place != AFAR:
			# A hand that lies along a ramp lies over the way in at any width.
			var least := 1 if cover == MindGuard.SIDES else BIG_BEARINGS
			var _ok3: bool = _t.check("%s: there is such a place" % name, beside >= least, "%d of %d" % [beside, BIG_BEARINGS])


func _kind(phase: int, cover: String, hz: int) -> void:
	await _begin(phase, cover)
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
func _opening(bearing: float, cover: String, big := false, place := AFAR) -> Dictionary:
	var told := {"in": 0, "hit": 0, "glove": false, "aimed": false, "crossed": false, "where": "", "big": false, "beside": false}
	var out := Vector2.RIGHT.rotated(bearing)
	# The ball dodges as an ordinary hand is marked. The big one still follows it then.
	_mind.big_blow = BigBlow.new()
	while not _mind.beat.running or not _mind.attacks.is_empty() or _mind.guard_open():
		_put(out * ROUND_R, Vector2.ZERO)
		await physics_frame
	_mind.guard.start_piece()
	_mind.guard.cover = cover
	_mind.guard.gloves = 2 if _mind.phase == 2 else 1
	# Which hand comes is settled as the round begins.
	if big:
		var due := BigBlow.new()
		for blow in BigBlow.BETWEEN:
			due.marked(false)
		_mind.big_blow = due
	_mind.beat.position = Mind.MindBeat.CYCLE - 0.1 if big else Mind.MARK - 0.1
	var hits: int = _mind.landings.size()
	while _mind.attacks.is_empty():
		_put(out.rotated(DODGED) * ROUND_R, Vector2.ZERO)
		await physics_frame
	var hand: Mind.Hazard = _mind.attacks[0]["hazards"][0]
	while hand.aiming():
		_put(out.rotated(DODGED) * ROUND_R, Vector2.ZERO)
		await physics_frame
	told["aimed"] = hand.contains(_game.player.ball_position())
	told["big"] = hand.big and is_equal_approx(hand.half_width, Mind.MindAttacks.HAND_HALF * BigBlow.WIDER)
	var from := out * ROUND_R
	var line := WrongWay.ways_in(cover, from, _mind.room.ramps())[0]
	if place != AFAR:
		var found := _beside(hand, cover, place == FURTHER)
		told["beside"] = not found.is_empty()
		if told["beside"]:
			line = found
			from = line[0]
	while not _mind.guard_open():
		_put(from, out.orthogonal() * SPEED if place == AFAR else Vector2.ZERO)
		await physics_frame
	var gone := 0.0
	while _mind.guard_open() and (gone < 1.0 or not _mind.attacks.is_empty()):
		gone += SPEED / Engine.physics_ticks_per_second
		var at := _along(line, gone)
		_put(at, (_along(line, gone + 0.5) - at).normalized() * SPEED)
		await physics_frame
		for attack: Dictionary in _mind.attacks:
			var h = attack["hazards"][0]
			if attack["family"] == "lane" and OS.get_cmdline_user_args().has("--plant-wide-stays"):
				attack["brief"] = false
				attack["over"] = false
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


# A way in that starts just beside the hand and soon runs into it, where a hand of the common width would be clear of every
# way in from there, or `further` round, where the wide one is clear of them too but for its last metres. Over the ramps
# none runs into it in time: a ramp that far round from the hand has its foot 8 m and more from the lane. There the ball
# starts beside the lane and rolls off it. Empty when there is none.
func _beside(hand: Mind.Hazard, cover: String, further: bool) -> PackedVector2Array:
	var way := Vector2(hand.heading.x, hand.heading.z)
	var common := Mind.MindAttacks.HAND_HALF + float(_game.tuning.RADIUS)
	var wide := hand.half_width + float(_game.tuning.RADIUS)
	@warning_ignore("unsafe_method_access")
	var ramps: Array[Vector2] = _mind.room.ramps()
	for r: float in range(int(BESIDE_R.x), int(BESIDE_R.y)):
		for turn in range(-60, 61):
			var from := way.rotated(deg_to_rad(turn)) * r
			if absf(from.dot(way.orthogonal())) < hand.half_width + OFF_EDGE:
				continue
			var ways := WrongWay.ways_in(cover, from, ramps)
			var least := INF
			for line in ways:
				least = minf(least, WrongWay.apart(line, way * WrongWay.FROM_R, way * hand.length))
			if (least < wide) if further else (least < common or least >= wide):
				continue
			for line in ways:
				if cover == MindGuard.SIDES or absf(_along(line, SOON * SPEED).dot(way.orthogonal())) < hand.half_width - 0.1:
					return line
	return PackedVector2Array()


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
