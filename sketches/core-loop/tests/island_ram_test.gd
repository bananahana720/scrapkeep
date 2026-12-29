# smoke: solo fixed-fps=15 timeout=360s
extends SceneTree

# The Islands' Warden is hit when the ball touches the hand that is drawn, and not before. Down in the bowl he holds his
# open palm out against the ball. A ball aimed up to 4 m beside his middle meets it; one that passes 2 m clear of the
# hand, one that turns away and one that drives off does not. The ball's own path is the same with him and without.
# The last blow empties the bar at once and carries him off along the ball's line.
# A heavy ball's first ram cuts the next rope as well, and its second ram is the last. One just too light needs all three.
# He folds a finger for every part he has lost. A ball that flies where a finger stood before does not touch him.
# PLANT --plant-wide-palm -> [60 Hz: with folded fingers only a touch of the drawn hand is a ram], [90 Hz: with folded fingers only a touch of the drawn hand is a ram], [120 Hz: with folded fingers only a touch of the drawn hand is a ram]
# In parts: `--hz=60`, `90` or `120` runs one frame rate, `--part=aimed`, `folded`, `moves` or `post` one group of checks. Without
# them everything runs, in the same order.
# PLANT --plant-air -> [60 Hz, 14 m/s: the blow falls when the ball touches the drawn hand], [60 Hz, 14 m/s: a ball that passes clear of the hand is no ram], [90 Hz, 20 m/s: the blow falls when the ball touches the drawn hand], [90 Hz, 20 m/s: a ball that passes clear of the hand is no ram], [120 Hz, 28 m/s: the blow falls when the ball touches the drawn hand], [120 Hz, 28 m/s: a ball that passes clear of the hand is no ram]
# PLANT --plant-near-miss -> [60 Hz, 14 m/s: a ball that passes clear of the hand is no ram], [90 Hz, 20 m/s: a ball that passes clear of the hand is no ram], [120 Hz, 28 m/s: a ball that passes clear of the hand is no ram] : and no other check
# PLANT --plant-fetch -> [60 Hz, 14 m/s: a ball that passes clear of the hand is no ram], [90 Hz, 20 m/s: a ball that passes clear of the hand is no ram], [120 Hz, 28 m/s: a ball that passes clear of the hand is no ram]
# PLANT --plant-any-way -> [60 Hz: a ball that drives away from him is no ram], [90 Hz: a ball that drives away from him is no ram], [120 Hz: a ball that drives away from him is no ram]
# PLANT --plant-high -> [60 Hz, 14 m/s: a ball aimed at him meets him], [90 Hz, 20 m/s: a ball aimed at him meets him], [120 Hz, 28 m/s: a ball aimed at him meets him]
# PLANT --plant-post -> [60 Hz: a ball reaches the hand that came down on a post], [90 Hz: a ball reaches the hand that came down on a post], [120 Hz: a ball reaches the hand that came down on a post]
# PLANT --plant-push -> [60 Hz: the ball's path is the same without him], [90 Hz: the ball's path is the same without him], [120 Hz: the ball's path is the same without him]
const T := preload("res://tests/support/t.gd")
const Picture := preload("res://tests/support/picture_body.gd")
const Warden := preload("res://src/combat/warden.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Body := preload("res://assets/models/warden_mind.glb")

const GROUND := 46.0
const SPEEDS := [14.0, 20.0, 28.0]
const AIMED := [-4.0, -3.1, -2.2, -1.3, -0.4, 0.4, 1.3, 2.2, 3.1, 4.0]
const CLEAR := [-9.5, -8.6, -7.8, -7.2, -6.7, 6.7, 7.2, 7.8, 8.6, 9.5]
# So long before it would reach him the ball is put on its line.
const LEAD_S := 1.0
# From so far the ball rolls that brings him down.
const RUN_UP_M := 88.0
# So near he is down and keeps his place, and the ball that brought him has not reached him. It is put back on its line, and
# he stands still before it gets there again.
const SHORT_OF_HIM_M := 12.0
# Balls in the air reach the fingers, which point up: so high over the ground, and so far beside his middle. The highest
# fly over fingers that are folded.
const HIGH := [4.0, 6.5, 9.0, 10.5, 11.5, 12.0, 12.5, 13.0, 14.0]
const HIGH_BESIDE := [-3.0, -1.0, 1.0, 3.0]
const HIGH_RUN_M := 9.0
const FOLDS := {"chunk_lost": "Finger3", "chunk_lost_ring": "Finger2", "chunk_lost_middle": "Finger1", "chunk_lost_index": "Finger0"}
# The palm's box was once so tall that it held the first joints too. From its present middle it reaches as high like this.
const WIDE_PALM := Vector3(6.8, 15.5, 0.7)
# Half a metre into the picture at most, and never more than this much air before it.
const AIR := 0.5

# The bowl, and before it the gap out of which the first rope comes up.
class Bowl:
	func height(_x: float, z: float) -> float:
		return GROUND if z > 300.0 else -60.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for point in points:
			out.append(height(point.x, point.y))
		return out

class Fleet:
	var ctx = null
	var heard := Events.new()

	func events() -> Events:
		return heard

	func discover(_id: String, _at: Vector3) -> void:
		pass

# Two posts on the ground, like the high sign's. They break where they are told to.
class Posts extends Node3D:
	var whole: Array[StaticBody3D] = []

	func stand(at: Vector3) -> void:
		var post := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var trunk := CylinderShape3D.new()
		trunk.radius = 0.4
		trunk.height = 14.0
		shape.shape = trunk
		post.add_child(shape)
		add_child(post)
		post.global_position = at + Vector3.UP * 7.0
		whole.append(post)

	func run(_on: bool) -> void:
		pass

	func ball_away(_metres: float) -> void:
		pass

	func break_at(point: Vector3) -> void:
		if T.plant_active("--plant-post"):
			return
		for post in whole.duplicate():
			if (post.global_position - point).slide(Vector3.UP).length() < 3.0:
				whole.erase(post)
				post.free()

var t
var _world: Node3D
var _player: Player
var _hand: Warden
var _driver
var _drawn: Picture
var _picture: Node3D
var _struck: Array[int] = []
var _hz := 0
# The way the ball came to its last start: from where, how fast, and for how many ticks each time.
var _run_up := []


func _initialize() -> void:
	t = T.new("island_ram_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	var rates := [60, 90, 120]
	var part := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			rates = rates.filter(func(hz: int) -> bool: return hz == int(arg.trim_prefix("--hz=")))
		elif arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	if rates.is_empty() or part not in ["", "aimed", "folded", "moves", "post"]:
		t.check("the part that is asked for exists", false, " ".join(OS.get_cmdline_user_args()))
		rates = []
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		_hz = hz
		if part in ["", "aimed"]:
			await _yardstick(AIMED if hz == rate else [-4.0, 0.0, 4.0], CLEAR if hz == rate else [-6.7, 6.7])
		if part in ["", "folded"]:
			await _folded(HIGH_BESIDE if hz == rate else [-1.0])
		if part in ["", "post"]:
			await _on_a_post()
		if part not in ["", "moves"]:
			continue
		await _turns_away()
		await _same_path()
		await _slow_after_the_cut(28.0)
		await _slow_after_the_cut(0.0)
		await _last_blow()
		await _heavy_blow()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _build(with_him: bool) -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900, 2, 900)
	shape.shape = box
	deck.add_child(shape)
	_world.add_child(deck)
	deck.position = Vector3(0, GROUND - 1.0, 520)
	_player = Player.new()
	var events := Events.new()
	_world.add_child(events)
	_world.add_child(_player)
	_player.source = Intent.Scripted.new()
	_player.setup(Tuning.new(), events, Vector3(0, GROUND + 1.0, 420))
	_hand = null
	if not with_him:
		return
	_hand = Warden.new()
	_world.add_child(_hand)
	_hand.setup(_player, Bowl.new(), _world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	var picture := Body.instantiate() as Node3D
	picture.position.y = -Warden.HALF_HEIGHT
	_hand.add_child(picture)
	_hand.wear_solid(picture.find_child("Skeleton3D", true, false) as Skeleton3D)
	_picture = picture
	_drawn = Picture.new(picture, _world)
	_hand.fleet = Fleet.new()
	_world.add_child(_hand.fleet.heard)
	_struck.clear()
	_hand.fleet.heard.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float) -> void: _struck.append(Engine.get_physics_frames()))
	_driver = _hand.mount_driver
	if T.plant_active("--plant-fetch"):
		_driver.keeps_m = 40.0
	if T.plant_active("--plant-any-way"):
		_driver.ram_mps = -INF
	if T.plant_active("--plant-high"):
		_driver.palm_height = 9.0


# He comes down for a ball that rolls this way, and it is taken off its line before it reaches him. When he is down it
# starts again on a line so far beside his middle.
func _start(rope: int, speed: float, beside: float) -> Dictionary:
	var way := Vector3.BACK.rotated(Vector3.UP, 0.7 * rope)
	var far := Vector3(0, GROUND + 1.0, 520) - way * RUN_UP_M
	_player.reset_to(far, way * 28.0)
	_run_up = [[far, way * 28.0, 0]]
	_driver.gone[rope] = true
	var hits: int = _driver.hits
	for i in _hz * 5:
		await physics_frame
		_run_up[-1][2] += 1
		if (_driver.meets().at - _player.shown_position()).slide(Vector3.UP).length() < SHORT_OF_HIM_M:
			break
	far = _player.shown_position() - _driver.meets().way * RUN_UP_M
	_player.reset_to(far, _driver.meets().way * 28.0)
	_run_up.append([far, _driver.meets().way * 28.0, 0])
	for i in _hz * 2:
		await physics_frame
		_run_up[-1][2] += 1
		if _driver.stands_ready():
			break
	var wait: Dictionary = _driver.meets()
	if _driver.hits > hits:
		t.check("%d Hz: he is down before a ball has touched him" % _hz, false)
	way = wait.way
	var at: Vector3 = wait.at - way * speed * LEAD_S + way.cross(Vector3.UP) * beside
	at.y = GROUND + 1.0
	_player.reset_to(at, way * speed)
	_run_up.append([at, way * speed, 0])
	# Not before: the ball that brings him down would take the blow, and nothing after it could count any more.
	if T.plant_active("--plant-air"):
		_driver.skin = Islands.EYE
	return wait


# How far the ball is from what is drawn, in steps of a quarter of a metre. Beyond 3 m it is 3 m.
func _air() -> float:
	_drawn.follow()
	for step in 13:
		if _drawn.near(_player.shown_position(), Tuning.RADIUS + 0.25 * step):
			return 0.25 * step
	return 3.0


func _rolls_past(seconds: float) -> Dictionary:
	var before: int = _driver.hits
	var least := INF
	for i in int(seconds * _hz):
		await physics_frame
		if not is_instance_valid(_hand):
			return {"hit": _driver.hits > before, "air": INF, "least": least}
		least = minf(least, _hand.nearest_point(_player.shown_position()).distance_to(_player.shown_position()) - Tuning.RADIUS)
		if _driver.hits > before:
			return {"hit": true, "air": _air(), "least": least}
	return {"hit": false, "air": INF, "least": least}


func _yardstick(aimed: Array, clear: Array) -> void:
	for speed: float in SPEEDS:
		var met := 0
		var worst := 0.0
		var missed: Array[float] = []
		for beside: float in aimed:
			_build(true)
			await _start(0, speed, beside)
			var end := await _rolls_past(LEAD_S * 2.2)
			if end.hit:
				met += 1
				worst = maxf(worst, end.air)
			else:
				missed.append(beside)
			_world.free()
		t.check("%d Hz, %.0f m/s: a ball aimed at him meets him" % [_hz, speed], met >= aimed.size() * 0.9, "%d of %d, missed at %s" % [met, aimed.size(), missed])
		t.check("%d Hz, %.0f m/s: the blow falls when the ball touches the drawn hand" % [_hz, speed], met > 0 and worst <= AIR, "%.2f m of air at most" % worst)
		var wrong: Array[float] = []
		var nearest := INF
		# Only a ball that he waits for can be a wrong ram. One that comes when his blow is spent proves nothing.
		var waited := 0
		for beside: float in clear:
			_build(true)
			await _start(0, speed, beside)
			waited += int(_driver.stands_ready())
			if T.plant_active("--plant-near-miss"):
				_driver.skin = Islands.EYE
			var end := await _rolls_past(LEAD_S * 1.6)
			nearest = minf(nearest, end.least)
			if end.hit:
				wrong.append(beside)
			_world.free()
		t.check("%d Hz, %.0f m/s: a ball that passes clear of the hand is no ram" % [_hz, speed], wrong.is_empty() and waited == clear.size(),
				"he waited for %d of %d, counted at %s, nearest %.1f m" % [waited, clear.size(), wrong, nearest])


# Every finger as its own clip leaves it.
func _fold() -> void:
	var player := _picture.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := _picture.find_child("Skeleton3D", true, false) as Skeleton3D
	var poses := {}
	for clip: String in FOLDS:
		player.play(clip)
		player.seek(player.current_animation_length, true)
		for joint in 3:
			var bone := skeleton.find_bone("%s_%d" % [FOLDS[clip], joint])
			poses[bone] = skeleton.get_bone_pose(bone)
	player.stop(true)
	var before := {}
	skeleton.reset_bone_poses()
	for bone: int in poses:
		before[bone] = skeleton.get_bone_global_pose(bone).origin
	for bone: int in poses:
		skeleton.set_bone_pose(bone, poses[bone])
	var moved := 0.0
	for bone: int in poses:
		moved = maxf(moved, before[bone].distance_to(skeleton.get_bone_global_pose(bone).origin))
	t.check("%d Hz: the fingers are folded" % _hz, moved > 1.0, "%.1f m" % moved)
	if T.plant_active("--plant-wide-palm"):
		for owner_id in _hand.get_shape_owners():
			for k in _hand.shape_owner_get_shape_count(owner_id):
				var box := _hand.shape_owner_get_shape(owner_id, k) as BoxShape3D
				if box != null and box.size.is_equal_approx(Vector3(6.8, 5.0, 0.7)):
					box.size = WIDE_PALM


func _folded(besides: Array) -> void:
	var met := 0
	var passed := 0
	var worst := 0.0
	var at := []
	for high: float in HIGH:
		for beside: float in besides:
			_build(true)
			_fold()
			var wait := await _start(0, 28.0, beside)
			var from: Vector3 = _hand.global_position - wait.way * HIGH_RUN_M + wait.way.cross(Vector3.UP) * beside
			from.y = GROUND + high
			_player.reset_to(from, wait.way * 28.0)
			var end := await _rolls_past(HIGH_RUN_M / 28.0 * 2.0)
			if end.hit:
				met += 1
				worst = maxf(worst, end.air)
				if end.air > AIR:
					at.append([high, beside, end.air])
			else:
				passed += 1
			_world.free()
	t.check("%d Hz: with folded fingers only a touch of the drawn hand is a ram" % _hz, at.is_empty(), "%d met, %d passed, %.2f m of air at most, too far off at %s" % [met, passed, worst, at])
	if besides.size() > 1:
		t.check("%d Hz: some of them meet him and some pass him" % _hz, met > 0 and passed > 0, "%d met, %d passed" % [met, passed])


func _turns_away() -> void:
	_build(true)
	var wait := await _start(0, 28.0, 0.0)
	# 14 m before him it turns off to the side.
	for i in int(0.5 * _hz):
		await physics_frame
	var side: Vector3 = wait.way.cross(Vector3.UP)
	_player.reset_to(_player.shown_position(), (side * 0.9 + wait.way * 0.436) * 28.0)
	var end := await _rolls_past(0.9)
	t.check("%d Hz: a ball that turns away before him is no ram" % _hz, not end.hit, "%.1f m of air at least" % end.least)
	_world.free()
	_build(true)
	wait = await _start(0, 28.0, 0.0)
	# It lies against the back of his hand and drives off.
	var behind: Vector3 = _hand.global_position + wait.way * 12.0
	behind.y = GROUND + 1.0
	behind = _hand.nearest_point(behind) + wait.way * Tuning.RADIUS
	behind.y = GROUND + 1.0
	_player.reset_to(behind, wait.way * 28.0)
	end = await _rolls_past(0.4)
	t.check("%d Hz: a ball that drives away from him is no ram" % _hz, not end.hit and end.least < 0.6, "%.2f m of air at least" % end.least)
	_world.free()


func _path(with_him: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in int(2.2 * _hz):
		await physics_frame
		if with_him and T.plant_active("--plant-push") and _driver.hits == 1 and i % 7 == 0:
			_player.crowd_control("knock", Vector3.UP * 0.5 * _hz)
		out.append(_player.body().global_position)
		out.append(_player.state.velocity)
	return out


func _same_path() -> void:
	_build(true)
	await _start(0, 28.0, 1.0)
	var with_him := await _path(true)
	var hits: int = _driver.hits
	t.eq("%d Hz: one ram, one blow, told once" % _hz, [hits, _struck.size()], [1, 1])
	_world.free()
	_build(false)
	for leg in _run_up:
		_player.reset_to(leg[0], leg[1])
		for i in leg[2]:
			await physics_frame
	var alone := await _path(false)
	t.check("%d Hz: the ball's path is the same without him" % _hz, with_him == alone,
			"%.4f m apart at the end" % with_him[-2].distance_to(alone[-2]))
	_world.free()


# His hand came down where a post stands, and the ball rolls straight at both.
func _on_a_post() -> void:
	_build(true)
	var sign := Posts.new()
	_driver.view().hang_sign(Islands.WHEELS[1].first, sign)
	var wait := await _start(0, 28.0, 0.0)
	var before: Vector3 = _hand.nearest_point(_player.shown_position()) - wait.way * 1.2
	before.y = GROUND
	sign.stand(before)
	_driver.posts.append({"first": Islands.WHEELS[1].first, "at": before})
	var fast := _player.state.velocity.length()
	var end := await _rolls_past(LEAD_S * 2.2)
	t.check("%d Hz: a ball reaches the hand that came down on a post" % _hz, end.hit and _player.state.velocity.length() > fast * 0.9,
			"%s, %.1f of %.1f m/s left" % [end.hit, _player.state.velocity.length(), fast])
	_world.free()


# The ball has cut a rope and hardly moves. He still comes down upright, his palm to where the cut came from.
# At 0 m/s the ball falls upright through the rope, and there is only the way from the ball to him.
func _slow_after_the_cut(speed: float) -> void:
	_build(true)
	var way := Vector3.BACK
	if speed > 0.0:
		_player.reset_to(Islands.slice_at(0, 84.0) - way * 30.0, way * speed + Vector3.UP * 14.0)
	else:
		_player.reset_to(Islands.slice_at(0, 84.0) + Vector3.UP * 4.0, Vector3.DOWN * 20.0)
	for i in _hz * 3:
		await physics_frame
		if _driver.cuts() > 0:
			break
	var cut: Vector3 = _player.state.velocity.slide(Vector3.UP).normalized()
	if speed == 0.0:
		cut = (_hand.global_position - _player.shown_position()).slide(Vector3.UP).normalized()
	_player.reset_to(Vector3(0, GROUND + 1.0, 480), cut * 3.0)
	for i in _hz * 6:
		await physics_frame
		if _driver.stands_ready():
			break
	var wait: Dictionary = _driver.meets()
	var turn: Basis = _hand.global_basis
	t.check("%d Hz: cut at %.0f m/s, then a slow ball: he stands upright and faces the way of the cut" % [_hz, speed],
			_driver.stands_ready() and wait.way.dot(cut) > 0.99 and absf(turn.determinant() - 1.0) < 0.01 and turn.y.dot(cut) > 0.99,
			"way %s, turned %s" % [wait.way, turn])
	_world.free()


func _heavy_blow() -> void:
	var bar := MonsterHeft.heavy_for_stage(5)
	var half := MonsterHeft.middling_for_stage(5)
	# The pieces left and the ropes gone after each ram. A ball of half the weight breaks one, but its first ram snaps the
	# next rope too: that one is paid with a ram, without a ride and a cut.
	for row: Array in [["light", half - 0.1, [2, 1, 0], [1, 2, 3]], ["half heavy", half + 0.1, [2, 1, 0], [2, 2, 3]],
			["just too light", bar - 0.1, [2, 1, 0], [2, 2, 3]], ["heavy", bar + 0.1, [1, 0], [2, 3]]]:
		_build(true)
		_hand.spec["heft"] = func() -> float: return row[1]
		var bars: Array[int] = []
		var ropes: Array[int] = []
		for blow in row[2].size():
			var rope: int = _driver.gone.rfind(true) if _driver.gone.count(true) > _driver.hits else _driver.gone.find(false)
			await _start(rope, 24.0, 0.0)
			var end := await _rolls_past(LEAD_S * 2.2)
			if not t.check("%d Hz: ram %d of a ball %s counts" % [_hz, blow + 1, row[0]], end.hit):
				break
			bars.append(_hand.chunks_left() if is_instance_valid(_hand) else 0)
			ropes.append(_driver.gone.count(true))
			if blow + 1 < row[2].size():
				for i in int(2.2 * _hz):
					await physics_frame
		t.eq("%d Hz: the pieces left after each ram of a ball %s" % [_hz, row[0]], bars, row[2])
		t.eq("%d Hz: the ropes gone after each ram of a ball %s" % [_hz, row[0]], ropes, row[3])
		_world.free()
	# When all three ropes are already cut before the first ram, neither heavy nor middling snaps a phantom rope.
	for row: Array in [["half heavy", half + 0.1, 1, 2, 0], ["heavy", bar + 0.1, 2, 1, 0]]:
		_build(true)
		_hand.spec["heft"] = func() -> float: return row[1]
		var snaps := []
		var told := []
		_hand.fleet.heard.world_fact.connect(func(kind: String, _at: Vector3) -> void:
			if kind == Islands.ROPE_SNAPS:
				snaps.append(kind))
		_hand.fleet.heard.weight_told.connect(func(strength: float) -> void: told.append(strength))
		_driver.gone[0] = true
		_driver.gone[1] = true
		await _start(2, 24.0, 0.0)
		var end := await _rolls_past(LEAD_S * 2.2)
		t.check("%d Hz: %s with all ropes already cut counts" % [_hz, row[0]], end.hit)
		t.eq("%d Hz: %s with all ropes already cut leaves hits=%d chunks=%d" % [_hz, row[0], row[2], row[3]],
				[_driver.hits, _hand.chunks_left() if is_instance_valid(_hand) else 0, _driver.gone.duplicate()],
				[row[2], row[3], [true, true, true]])
		t.eq("%d Hz: %s with all ropes already cut emits no phantom snap or weight" % [_hz, row[0]],
				[snaps.size(), told.size()], [row[4], row[4]])
		_world.free()


func _last_blow() -> void:
	_build(true)
	var bars: Array[int] = []
	for rope in 3:
		await _start(rope, 24.0, 0.0)
		var end := await _rolls_past(LEAD_S * 2.2)
		if not t.check("%d Hz: ram %d counts" % [_hz, rope + 1], end.hit):
			_world.free()
			return
		bars.append(_hand.chunks_left())
		t.check("%d Hz: the hook leaves him alone while he flies off from ram %d" % [_hz, rope + 1], not _hand.draws_hook() and _hand.laid_open())
		if rope < 2:
			for i in int(2.2 * _hz):
				await physics_frame
	t.eq("%d Hz: each blow takes its part of the bar at once, the last one too" % _hz, bars, [2, 1, 0])
	var way := _player.state.velocity.normalized()
	var aside := 0.0
	var low := INF
	var alive := 0
	for i in int(3.0 * _hz):
		await physics_frame
		if not is_instance_valid(_hand) or _hand.is_dead():
			break
		alive += 1
		if i > 0.2 * _hz and i < 1.5 * _hz:
			var to := _hand.global_position - _player.shown_position()
			aside = maxf(aside, rad_to_deg(to.slide(Vector3.UP).angle_to(way)))
			low = minf(low, to.y)
	t.check("%d Hz: he flies off along the ball's line, in sight for 1.5 s" % _hz, aside < 6.0 and low > -1.0, "%.1f degrees aside, %.1f m up at least" % [aside, low])
	t.near("%d Hz: the fight ends when he has fallen" % _hz, float(alive) / _hz, Islands.FALL, 0.1)
	_world.free()
