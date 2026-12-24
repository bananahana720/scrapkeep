# smoke: timeout=240s (the real Dam park, headless)
extends SceneTree

# The gate crane's places along the canal (assets/park/park_dam/sites.json): how often the ground leaves it no room
# on either side of a ball that rolls into its hanging leaf and straight on at it. And it never stays long on the rock
# above the ball: from there it winds nothing up and comes down, or it does not land there at all. It comes down on no
# place that is shut to it, and with every way down shut it hangs on its crane until one opens.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")

const WAYS := 24
const FROM_M := 8.0
# At most this share of the ways a ball can come may find it hemmed in.
const RARE := 0.1
const UP_AT_MOST_S := 5.0
const UP_M := 8.0
# Rocks it landed on, and where the ball rolls below them.
const ROCKS := [[Vector2(105, 81), Vector2(128, 81)], [Vector2(-3, 31), Vector2(8, 31)], [Vector2(52, 0), Vector2(10, 0)], [Vector2(99, 0), Vector2(128, 0)]]
const RIDE := [Vector2(128, 0), Vector2(128, 30), Vector2(128, 60), Vector2(128, 90), Vector2(128, 120), Vector2(129, 183)]

const SHUT_M := 6.0

var t := T.new("crane_canal_test")
var game


# A stand-in for something too narrow for it: round `at`, or everywhere.
class Shut extends Node:
	var at := Vector3.ZERO
	var round_m := INF

	func shuts(place: Vector3, _body: float) -> bool:
		return Vector2(place.x - at.x, place.z - at.z).length() < round_m


func _initialize() -> void:
	await _open()
	var row: Dictionary = RogueDirector.read_sites("park_dam").rogue_places[0]
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(float(row.at[0]), float(row.at[1]), 3.6))
	rogue.set_physics_process(false)
	rogue.fit_site(float(row.radius_m))
	var came := 0
	var hemmed := 0
	for spot in [row.at] + row.stands + row.goes_ahead:
		rogue.global_position = game.ctx.terrain.drop_point(float(spot[0]), float(spot[1]), rogue.half_height + 0.1)
		await physics_frame
		var here := [0, 0]
		for i in WAYS:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / WAYS)
			var from: Vector3 = rogue.global_position - way * FROM_M * rogue.site_scale
			var ball: Vector3 = game.ctx.terrain.drop_point(from.x, from.z, 1.05)
			if not rogue.ball_can_come(rogue.global_position, ball):
				continue
			rogue.look_at(Vector3(ball.x, rogue.global_position.y, ball.z))
			here[0] += 1
			here[1] += 1 if rogue.gives_way_to(ball, way) == 0.0 else 0
		print("     at %s: %d of %d ways hemmed in" % [spot, here[1], here[0]])
		came += here[0]
		hemmed += here[1]
	t.check("the ground seldom leaves it no room beside the ball", came > WAYS and float(hemmed) / maxf(1.0, came) <= RARE, "%d of %d" % [hemmed, came])
	rogue.free()
	for rock in ROCKS:
		await _comes_down(row, rock[0], rock[1])
	await _rides(row)
	await _keeps_off_shut_places(row)
	await _hangs_with_no_way_down(row)
	game.free()
	quit(t.verdict())


func _fighter(row: Dictionary, at: Vector2) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(at.x, at.y, 3.6))
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(row)
	return rogue


func _ball_to(at: Vector2, velocity := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.y, 1.05), velocity)


# High over the ball, where no ball rolls to it: measured from outside, whatever the machine itself makes of it.
func _is_out_of_reach(rogue: Node3D) -> bool:
	var ball: Vector3 = game.player.ball_position()
	return rogue.global_position.y - rogue.half_height - ball.y > UP_M and not rogue.ball_can_come(rogue.global_position, ball)


# Up there with its fight on it winds nothing up, and is down within the time.
func _comes_down(row: Dictionary, rock: Vector2, below: Vector2) -> void:
	_ball_to(below)
	var rogue := _fighter(row, rock)
	var to: Vector3 = (rogue.global_position - game.player.ball_position()) * Vector3(1.0, 0.0, 1.0)
	game.camera.snap(to.normalized())
	await physics_frame
	var high: float = rogue.global_position.y - rogue.half_height - game.player.ball_position().y
	rogue.begin_act(rogue.Act.AIM)
	var up := 0.0
	var blows := 0
	var was := -1
	while _is_out_of_reach(rogue) and up < 15.0:
		_ball_to(below)
		await physics_frame
		up += 1.0 / Engine.physics_ticks_per_second
		blows += 1 if rogue.act != was and rogue.act in [rogue.Act.CAST, rogue.Act.LIFT] else 0
		was = rogue.act
	t.check("on the rock at %s it begins no blow and is down again in time" % rock, up <= UP_AT_MOST_S and blows == 0, "%.1f m over the ball, %.1f s, %d blows" % [high, up, blows])
	rogue.free()


# On the first of the rocks, from `from` on, that it is perched on, with its fight on. Null on none.
func _perched(row: Dictionary, from := 0) -> Node3D:
	for rock in ROCKS.slice(from):
		_ball_to(rock[1])
		var rogue := _fighter(row, rock[0])
		var to: Vector3 = (rogue.global_position - game.player.ball_position()) * Vector3(1.0, 0.0, 1.0)
		game.camera.snap(to.normalized())
		await physics_frame
		if rogue.is_perched():
			return rogue
		rogue.free()
	return null


func _first_way_down(rogue: Node3D) -> Vector3:
	for spot in rogue.ways_down():
		if rogue.ball_can_come(spot, game.player.ball_position()):
			return spot
	return Vector3.INF


func _keeps_off_shut_places(row: Dictionary) -> void:
	var rogue: Node3D = await _perched(row)
	t.check("it is perched on one of the rocks", rogue != null)
	if rogue == null:
		return
	var ball: Vector3 = game.player.ball_position()
	var shut := Shut.new()
	shut.at = _first_way_down(rogue)
	shut.round_m = SHUT_M
	shut.add_to_group(rogue.SHUT_PLACES)
	root.add_child(shut)
	var other := _first_way_down(rogue)
	t.check("with its nearest way down shut it takes another", shut.at.is_finite() and other.is_finite() and not shut.shuts(other, 0.0), "%s, then %s" % [shut.at.round(), other.round()])
	rogue.begin_act(rogue.Act.AIM)
	var spent := 0.0
	while (_is_out_of_reach(rogue) or rogue.in_flight()) and spent < 15.0:
		_ball_to(Vector2(ball.x, ball.z))
		await physics_frame
		spent += 1.0 / Engine.physics_ticks_per_second
	t.check("and comes down clear of the shut place", spent <= UP_AT_MOST_S and not shut.shuts(rogue.global_position, 0.0), "%.1f s, %s" % [spent, rogue.global_position.round()])
	shut.free()
	rogue.free()


func _hangs_with_no_way_down(row: Dictionary) -> void:
	# It stays on the third rock. From the nearer ones it slides off its edge, which is a way down too.
	var rogue: Node3D = await _perched(row, 2)
	t.check("it stays on a far rock", rogue != null)
	if rogue == null:
		return
	var ball: Vector3 = game.player.ball_position()
	var shut := Shut.new()
	shut.add_to_group(rogue.SHUT_PLACES)
	root.add_child(shut)
	rogue.begin_act(rogue.Act.AIM)
	var hz := Engine.physics_ticks_per_second
	var hung := 0
	var first := -1
	var aimed := 0
	var blows := 0
	for i in 20 * hz:
		_ball_to(Vector2(ball.x, ball.z))
		await physics_frame
		var act: int = rogue.act
		if act == rogue.Act.SLUMP:
			hung += 1
			first = i if first < 0 else first
		elif first >= 0:
			aimed += 1 if act == rogue.Act.AIM else 0
		blows += 1 if act in [rogue.Act.CAST, rogue.Act.LIFT] else 0
	t.check("with no way down it hangs on its crane and winds nothing up", first >= 0 and first <= 6 * hz and hung * 2 > 20 * hz - first and aimed == 0 and blows == 0, "hung after %.1f s, %.1f s of 20 in all, %d steps aiming, %d blows" % [first / float(hz), hung / float(hz), aimed, blows])
	shut.free()
	var spent := 0.0
	while _is_out_of_reach(rogue) and spent < 20.0:
		_ball_to(Vector2(ball.x, ball.z))
		await physics_frame
		spent += 1.0 / hz
	t.check("and once a way opens it is down", spent < 10.0, "%.1f s" % spent)
	rogue.free()


# A fight down the canal and back: never longer up there than that.
func _rides(row: Dictionary) -> void:
	_ball_to(RIDE[0])
	var rogue := _fighter(row, Vector2(120, 30))
	rogue.begin_act(rogue.Act.AIM)
	var hz := Engine.physics_ticks_per_second
	var gone := 0.0
	var up := 0.0
	var longest := 0.0
	var where := Vector3.ZERO
	var whole := 0.0
	var blows := 0
	var told := ""
	var looks := Vector3.ZERO
	var before := Vector3(RIDE[0].x, 0.0, RIDE[0].y)
	var was := -1
	for i in 60 * hz:
		if not is_instance_valid(rogue):
			break
		gone += 12.0 / hz
		var along := pingpong(gone, 180.0)
		var at: Vector2 = RIDE[0]
		for k in RIDE.size() - 1:
			var length: float = RIDE[k].distance_to(RIDE[k + 1])
			at = RIDE[k].lerp(RIDE[k + 1], minf(1.0, along / length))
			if along <= length:
				break
			along -= length
		# The player looks where the ball rolls.
		var ahead := Vector3(at.x, 0.0, at.y) - before
		before = Vector3(at.x, 0.0, at.y)
		if ahead.length() > 0.001 and ahead.normalized().dot(looks) < 0.9:
			looks = ahead.normalized()
			game.camera.snap(looks)
		_ball_to(at, Vector3(0.0, 0.0, 12.0 if fmod(gone, 360.0) < 180.0 else -12.0))
		await physics_frame
		if not is_instance_valid(rogue):
			break
		up = up + 1.0 / hz if _is_out_of_reach(rogue) else 0.0
		whole += 1.0 / hz if up > 0.0 else 0.0
		if up > longest:
			longest = up
			where = rogue.global_position
		blows += 1 if rogue.act != was and rogue.act in [rogue.Act.CAST, rogue.Act.LIFT] else 0
		if rogue.act != was:
			told += " %.1f %s" % [float(i) / hz, String(rogue.Act.keys()[rogue.act]).to_lower()]
		was = rogue.act
	print("     its minute:%s" % told)
	t.check("in a minute's fight along the canal it is never out of the ball's reach for long, and it still fights", longest <= UP_AT_MOST_S and blows >= 5, "%.1f s at the longest, at %s, %.1f s in all, %d blows begun" % [longest, where.round(), whole, blows])
	if is_instance_valid(rogue):
		rogue.free()


func _open() -> void:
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
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(1):
			break
