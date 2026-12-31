# smoke: timeout=300s fixed-fps=90
# slow: fifteen cases, each waits for a pod to walk up, light its ring and blow.
extends SceneTree

# guards: src/combat/splitter_pod.gd _go_live
# PLANT --plant-blunt-edge -> [a ball 0.10 m inside the drawn edge]
# PLANT --plant-stays -> [one pod, side 0: nobody is hit], [a wall behind the ball, side 0: nobody is hit]
#
# A splitter pod's blow can always be left: by a ball that starts from its brakes a third of a second after it sees the
# ring, with a wall behind it and in a corner. With three or five pods round it their bodies push it aside, and it needs
# a dash, which knocks some of them out of their blow. The blow ends a little inside the ring that is drawn.
# `--plant-blunt-edge` takes that little out of the game, `--plant-stays` leaves the ball standing.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pod := preload("res://src/combat/splitter_pod.gd")
const T := preload("res://tests/support/t.gd")
const EDGE := " - EDGE_M"
const SEEN_S := 0.35
const WAYS := 24
# A ball that pushes this long and still comes on slower than this is held, also one that a pod pushes aside.
const HELD_S := 0.15
const HELD_SPEED := 1.5
const PAST_M := 2.4
# How near to the ball the pods come down, and how long a case may last. One pod blows and is done, a crowd never is.
const DROP_M := 7.0
const CASE_S := 9.0
const CROWD_S := 4.0
# From how many sides the pods come.
const SIDES := 2

var game: Game
var t := T.new("pod_ways_out_test")
var ball := Vector3.ZERO
var walls: Array[Node] = []
var pods := []
var hits := []
var blows := 0


func _initialize() -> void:
	if T.plant_active("--plant-blunt-edge"):
		var script: GDScript = load("res://src/combat/splitter_pod.gd")
		assert(script.source_code.contains(EDGE), "the planted line is gone")
		script.source_code = script.source_code.replace(EDGE, "")
		@warning_ignore("return_value_discarded")
		script.reload()
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	@warning_ignore("unsafe_method_access")
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	@warning_ignore("unsafe_method_access")
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	await _edge()
	for count: int in [1, 3, 5]:
		await _case("%d pods" % count if count > 1 else "one pod", count, [])
	await _case("a wall behind the ball", 1, [0.0])
	await _case("a wall and three pods", 3, [0.0])
	await _case("a corner behind the ball", 1, [-PI * 0.25, PI * 0.25])
	_clear()
	game.free()
	quit(t.verdict())


func _clear() -> void:
	for pod: Variant in pods:
		if is_instance_valid(pod):
			@warning_ignore("unsafe_method_access")
			pod.free()
	pods.clear()
	for wall: Node in walls:
		wall.free()
	walls.clear()
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.free()
	game.player.source.hold = {}
	hits.clear()
	blows = 0


func _pod(at: Vector3) -> Node3D:
	@warning_ignore("unsafe_method_access")
	var pod: Node3D = game.combat.spawn_enemy("splitter_pod", game.ctx.terrain.drop_point(at.x, at.z, 1.0))
	@warning_ignore("unsafe_property_access")
	pod.hp = 1.0e6
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	pod.hit_player.connect(func(amount: float, _shove: Vector3) -> void: hits.append(amount))
	pods.append(pod)
	return pod


# A ball that shows itself on the drawn edge, or a hand's width inside it, is outside. One well inside is hit.
func _edge() -> void:
	for edge_m: float in [-0.05, 0.1, 0.6]:
		_clear()
		@warning_ignore("unsafe_method_access")
		game.player.reset_to(ball)
		game.player.source.hold = {"brake_held": true}
		var pod := _pod(ball + Vector3(6.0, 0.0, 0.0))
		var ring: Variant = null
		for frame in int(8.0 * Engine.physics_ticks_per_second):
			await physics_frame
			@warning_ignore("unsafe_method_access")
			if ring == null and pod.telegraph() != null:
				@warning_ignore("unsafe_method_access")
				ring = pod.telegraph()
			@warning_ignore("unsafe_property_access")
			if ring != null and pod.blasts == 0:
				var out: float = ring.radius - edge_m
				@warning_ignore("unsafe_method_access")
				game.player.reset_to(game.ctx.terrain.drop_point(ring.center.x - out, ring.center.z, 1.05))
			@warning_ignore("unsafe_property_access")
			if pod.blasts > 0:
				break
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.eq("a ball %.2f m inside the drawn edge" % edge_m, hits.size() + int(pod.blasts == 0) * 9, int(edge_m > Pod.EDGE_M))


func _case(said: String, count: int, behind: Array) -> void:
	var all_blown := 0
	for turn in SIDES:
		_clear()
		var toward := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / SIDES + 0.3)
		@warning_ignore("unsafe_method_access")
		game.run.set_max_hp(99999.0)
		@warning_ignore("unsafe_method_access")
		game.player.reset_to(ball)
		game.player.source.hold = {"brake_held": true}
		for angle: float in behind:
			_wall(-toward.rotated(Vector3.UP, angle))
		for frame in 30:
			await physics_frame
		for n in count:
			var round_m := TAU * n / count if behind.is_empty() else (n - (count - 1) * 0.5) * 0.8
			@warning_ignore("return_value_discarded")
			_pod(ball + toward.rotated(Vector3.UP, round_m) * (DROP_M + n * 0.4))
		var spent := await _leave(CASE_S if count == 1 else CROWD_S)
		all_blown += spent
		@warning_ignore("return_value_discarded")
		t.eq("%s, side %d: nobody is hit" % [said, turn], hits.size(), 0)
	@warning_ignore("return_value_discarded")
	t.check("%s: %s" % [said, "pods do blow" if count == 1 else "rings do lie on the ball"], all_blown >= 1, "%d in all" % all_blown)


func _wall(out: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24.0, 8.0, 0.6)
	shape.shape = box
	body.add_child(shape)
	body.collision_layer = 1
	root.add_child(body)
	body.global_transform = Transform3D(Basis.looking_at(out), ball + out * 1.9)
	walls.append(body)


# The ball stands on its brakes until a ring lies on it, sees it, and takes the way that is out of every ring soonest.
# Then it brakes again.
func _leave(seconds: float) -> int:
	var seen := {}
	var way := Vector3.ZERO
	var dashed := false
	var rolled := 0
	var rate := Engine.physics_ticks_per_second
	for frame in int(seconds * rate):
		@warning_ignore("unsafe_method_access")
		var at: Vector3 = game.player.shown_position()
		@warning_ignore("unsafe_method_access")
		var rings := pods.filter(func(pod: Variant) -> bool: return is_instance_valid(pod) and pod.telegraph() != null and not pod.spent).map(func(pod: Node3D) -> Node3D: return pod.telegraph())
		@warning_ignore("unsafe_method_access")
		var over := rings.filter(func(ring: Node3D) -> bool: return ring.contains(at))
		for ring: Node3D in over:
			seen[ring] = int(seen.get(ring, 0)) + 1
		var known := over.filter(func(ring: Node3D) -> bool: return seen[ring] > int(SEEN_S * rate))
		if known.is_empty() and over.is_empty():
			way = Vector3.ZERO
			dashed = false
		elif not known.is_empty() and way == Vector3.ZERO:
			way = _way(at, over)
			rolled = 0
		elif way != Vector3.ZERO:
			rolled += 1
		if not known.is_empty():
			# Among several it dashes at once: they push a slow ball aside. Closed in, or held between two of them, it goes between
			# the two that stand widest apart, not at a wall.
			@warning_ignore("unsafe_method_access")
			var held: bool = rolled > int(HELD_S * rate) and game.player.planar_velocity().dot(way) < HELD_SPEED
			if (way == Vector3.ZERO or held or pods.size() > 1) and not dashed:
				dashed = true
				if way == Vector3.ZERO or held:
					way = _widest(at)
				if not T.plant_active("--plant-stays"):
					game.player.source.press["boost_pressed"] = true
		@warning_ignore("unsafe_method_access")
		game.camera.snap(Vector3.FORWARD)
		if way == Vector3.ZERO or T.plant_active("--plant-stays"):
			game.player.source.hold = {"brake_held": true}
		else:
			game.player.source.hold = {"move": Vector2(way.x, -way.z)}
		await physics_frame
		blows = pods.filter(func(pod: Variant) -> bool: return not is_instance_valid(pod) or pod.blasts > 0).size()
		if blows == pods.size():
			break
	return blows if pods.size() == 1 else seen.size()


func _way(at: Vector3, rings: Array) -> Vector3:
	var best := INF
	var pick := Vector3.FORWARD
	var space := root.world_3d.direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = SphereShape3D.new()
	@warning_ignore("unsafe_property_access")
	body.shape.radius = 0.8
	@warning_ignore("unsafe_method_access")
	body.exclude = [game.player.body().get_rid()]
	body.transform.origin = at + Vector3.UP * 0.4
	for n in WAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * n / WAYS)
		body.motion = way * 9.0
		var room: float = 9.0 * space.cast_motion(body)[0]
		for step in range(1, 36):
			var there := at + way * step * 0.25
			if step * 0.25 > room:
				break
			@warning_ignore("unsafe_method_access")
			if rings.all(func(ring: Node3D) -> bool: return not ring.contains(there)):
				# A way close past another pod counts as longer: that one walks.
				var past := pods.any(func(pod: Variant) -> bool:
					if not is_instance_valid(pod):
						return false
					@warning_ignore("unsafe_method_access")
					var to: Vector3 = (pod.global_position - at).slide(Vector3.UP)
					return to.dot(way) > 0.0 and (to - way * to.dot(way)).length() < PAST_M)
				var costs := step * 0.25 + (1.5 if past else 0.0)
				if costs < best:
					best = costs
					pick = way
				break
	return pick if best < INF else Vector3.ZERO


func _widest(at: Vector3) -> Vector3:
	var best := -INF
	var pick := Vector3.FORWARD
	for n in WAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * n / WAYS)
		if walls.any(func(wall: Node3D) -> bool: return way.dot((wall.global_position - at).normalized()) > 0.3):
			continue
		var near: float = pods.filter(func(pod: Variant) -> bool: return is_instance_valid(pod)).map(func(pod: Node3D) -> float: return -absf(way.angle_to((pod.global_position - at).slide(Vector3.UP)))).max()
		if -near > best:
			best = -near
			pick = way
	return pick
