extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# What a machine that gives way leaves as it was: a ram on it while it falls and one from the side. And a machine that stays on a wedged ball for seconds never gets the ball set beside it.

const LIES_S := 3.6
const GRID_DROP := 3.0
const GRID_ASIDE := [0.0, 0.5, 1.0, 1.5, 2.0, 2.4]
const GRID_AHEAD := [-2.4, -1.6, -0.8, 0.0, 0.8, 1.6, 2.4]
const FEW_ASIDE := [0.0, 1.0, 2.0]
const FEW_AHEAD := [-1.6, 0.0, 1.6]
# The solver and this test may differ by so much about where a hull begins.
const TOUCH_M := 0.08
# The share of its speed that a ball which drives at a hull brings toward it: within 60 degrees.
const DRIVES := 0.5
const PRESSED_M := 0.15
const OWN_HP := 60.0
const ONE_BLOW_S := 0.28
# Strikes that a chaser with its own health takes from one ram at that speed. The slower ball leaves it alive. The faster
# one rolls on over it, and that second strike ends it: with solid machines it did so in 10 of 12 falls at 26 m/s.
const OWN_HP_STRIKES := {14.0: 1, 26.0: 2}

var _struck := {}


func _suite() -> String:
	return "machine_on_ball_test"


func _all() -> void:
	_game.player.struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram":
			_struck[enemy.get_instance_id()] = int(_struck.get(enemy.get_instance_id(), 0)) + 1)
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for kind in ["chaser", "plated_brute"]:
			for speed in [14.0, 22.0]:
				for feet in [0.0, 0.4, 0.8, 1.3, 1.8]:
					await _rammed(kind, speed, feet, hz)
		await _lies(hz)
		await _cornered(hz)
		for kind in ["chaser", "plated_brute"]:
			await _slows(kind, hz)
		await _once(hz)
		var full := "--full" in OS.get_cmdline_user_args()
		for kind in ["chaser", "plated_brute", "ballast_heavy"] if full else ["chaser", "plated_brute"]:
			for speed in [14.0, 26.0] if full else [14.0]:
				await _grid(kind, speed, hz, GRID_ASIDE if full else FEW_ASIDE, GRID_AHEAD if full else FEW_AHEAD)


# A machine falls 3 m beside a rolling ball, at offsets all around it; --full plays 42 and a third machine. A ball that drives at it
# (within 60 degrees) rams it once, a near miss is none, and a machine that gave way has not changed the ball. Each fall is played before that with a ball
# that passes through all: a hull that it meets on its own way is one that it rams, or only brushes. A brush need not ram, but then the ball keeps its way.
func _grid(kind: String, speed: float, hz: int, asides: Array, aheads: Array) -> void:
	var spot := _spot("open")
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	var steps := int(1.0 * hz)
	var alone := PackedVector3Array()
	for i in steps:
		await physics_frame
		alone.append(_game.player.state.velocity)
	var falls := 0
	var crossed := 0
	var dodged := 0
	var missed := 0
	var ghosts := 0
	var twice := 0
	var pushed := 0
	var gave := 0
	var most := 0.0
	var brushed := 0
	var turned := 0
	var turned_most := 0.0
	for aside in asides:
		for ahead in aheads:
			var enemy := _drop(kind, spot, speed, aside, ahead)
			_game.player.exceptions.hold(enemy)
			var crosses := false
			var drives := 0.0
			for i in steps:
				await physics_frame
				if _meets(enemy, -TOUCH_M):
					drives = maxf(drives, _driven(enemy))
					crosses = true
			enemy = _drop(kind, spot, speed, aside, ahead)
			var touched := false
			var near := false
			var held := 0
			var solid := false
			var change := 0.0
			var change_all := 0.0
			for i in steps:
				await physics_frame
				touched = touched or _meets(enemy, -TOUCH_M)
				near = near or _meets(enemy, TOUCH_M)
				held += int(_game.player.exceptions.holding(enemy))
				solid = solid or _game.player.touches(enemy)
				change_all = maxf(change_all, (_game.player.state.velocity - alone[i]).length())
				if not solid:
					change = change_all
			var rams := int(_struck.get(enemy.get_instance_id(), 0))
			falls += 1
			crossed += int(crosses)
			var brush := crosses and drives <= DRIVES and rams == 0
			brushed += int(brush)
			turned += int(brush and change_all > NUDGE_MPS)
			turned_most = maxf(turned_most, change_all if brush else 0.0)
			dodged += int(crosses and rams == 0 and not brush)
			missed += int(rams == 0 and touched and not brush)
			ghosts += int(rams > 0 and not near)
			# A solid side ram that touches again after it is two rams, with or without the rule.
			twice += int(held > 0 and rams > 1)
			gave += int(held > 0)
			pushed += int(held > 0 and change > NUDGE_MPS)
			most = maxf(most, change)
			print("GRID %d %s %.0f m/s aside=%.1f ahead=%.1f touched=%s near=%s rams=%d held=%d solid=%s change=%.2f crosses=%s drives=%.2f" % [hz, kind, speed, aside, ahead, touched, near, rams, held, solid, change_all, crosses, drives])
	var label := "%d Hz, %s falls beside a ball at %.0f m/s, %d falls, %d gave way: " % [hz, kind, speed, falls, gave]
	_t.check(label + "none steps out of the way of its ram", crossed > 0 and dodged == 0, "%d of %d" % [dodged, crossed])
	_t.check(label + "every touch that it drives at is a ram", missed == 0, "%d missed" % missed)
	_t.check(label + "a brush without a ram neither knocks nor slows the ball", turned == 0, "%d of %d, %.1f m/s at most" % [turned, brushed, turned_most])
	_t.check(label + "no near miss is one", ghosts == 0, "%d counted" % ghosts)
	_t.check(label + "none counts twice", twice == 0, "%d did" % twice)
	_t.check(label + "the ball rolls on as it was", pushed == 0, "%d pushed, %.1f m/s at most" % [pushed, most])


func _drop(kind: String, spot: Vector3, speed: float, aside: float, ahead: float) -> Node3D:
	seed(7)
	var enemy := _place(kind, spot)
	enemy.knockdown(2.0, Vector3.UP, 0.01)
	var meets: float = spot.z + speed * sqrt(2.0 * GRID_DROP / Enemy.GRAVITY) + ahead
	enemy.global_position = Vector3(spot.x + aside, _game.ctx.terrain.height(spot.x + aside, meets) + Tuning.RADIUS * 2.0 + enemy.half_height + GRID_DROP, meets)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	_struck.clear()
	return enemy


# With its own health: a chaser that lives through all that is not struck again while the ball is still in it.
func _once(hz: int) -> void:
	var spot := _spot("open")
	# Every kill makes the ball heavier, and a heavier one rams harder.
	_game.combat.heft_override = 1.0
	for speed in OWN_HP_STRIKES:
		var rammed := 0
		var other := 0
		var wrong := 0
		var lives: bool = OWN_HP_STRIKES[speed] == 1
		for aside in FEW_ASIDE:
			for ahead in FEW_AHEAD:
				var enemy := _drop("chaser", spot, speed, aside, ahead)
				enemy.hp = OWN_HP
				var id := enemy.get_instance_id()
				# One that has long flown clear may be caught up with and struck once more.
				var before := 0
				var most := 0
				var clear := hz
				var left := OWN_HP
				for i in hz:
					await physics_frame
					var told := int(_struck.get(id, 0))
					var here: bool = is_instance_valid(enemy)
					clear = 0 if here and _game.player.exceptions.holding(enemy) else clear + 1
					if clear < int(ONE_BLOW_S * hz) or most == 0:
						most = maxi(most, told - before)
						left = enemy.hp if here else 0.0
					else:
						before = told
				if most > 0:
					rammed += 1
					other += int(most != OWN_HP_STRIKES[speed])
					wrong += int((left > 0.0) != lives)
		var label := "%d Hz, a chaser with its own health falls on a ball at %.0f m/s: " % [hz, speed]
		_t.check(label + ("one strike each" if lives else "the ram and the strike that ends it"), rammed > 0 and other == 0, "%d of %d otherwise" % [other, rammed])
		_t.check(label + ("it lives" if lives else "it dies"), wrong == 0, "%d of %d otherwise" % [wrong, rammed])
	_game.combat.heft_override = -1.0


# The ball loses its speed under a machine that has just given way to it and still waits for its ram.
func _slows(kind: String, hz: int) -> void:
	var spot := _spot("open")
	for left in [0.0, 3.0]:
		var caught := 0
		var stayed := 0
		var deepest := -INF
		var most := 0.0
		var longest := 0
		for aside in FEW_ASIDE:
			for ahead in FEW_AHEAD:
				var enemy := _drop(kind, spot, 14.0, aside, ahead)
				var waits := false
				for i in hz:
					await physics_frame
					if _game.player.exceptions.holding(enemy):
						waits = _struck.is_empty()
						break
				if not waits:
					continue
				caught += 1
				_game.player.set_velocity_now(Vector3(0.0, 0.0, left))
				var held := 0
				for i in 2 * hz:
					await physics_frame
					var at: Vector3 = _game.player.ball_position()
					deepest = maxf(deepest, _game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS - at.y)
					held += int(_game.player.exceptions.holding(enemy))
					if held > 0 and _game.player.exceptions.holding(enemy):
						most = maxf(most, _game.player.state.velocity.length() - left)
				stayed += int(_game.player.exceptions.holding(enemy))
				longest = maxi(longest, held)
		var label := "%d Hz, %s, ball slowed to %.0f m/s under it, %d times: " % [hz, kind, left, caught]
		_t.check(label + "never pressed into the ground", caught > 0 and deepest <= PRESSED_M, "%.2f m deep" % deepest)
		_t.check(label + "not pushed", most <= NUDGE_MPS, "%.2f m/s" % most)
		_t.check(label + "off it within a second", stayed == 0 and longest < hz, "%.2f s, %d stayed" % [float(longest) / hz, stayed])


# Whether a ball larger by `more` would overlap the hull that the engine has for this body.
func _meets(enemy: Node3D, more: float) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS + more
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = enemy.collision_layer
	query.transform.origin = _game.player.ball_position()
	return root.world_3d.direct_space_state.intersect_shape(query, 16).any(func(hit: Dictionary) -> bool: return hit.collider == enemy)


# How much of its speed the ball brings toward the nearest face of this body, 1.0 straight at it.
func _driven(enemy: Node3D) -> float:
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = enemy.collision_layer
	query.transform.origin = _game.player.ball_position()
	var face := root.world_3d.direct_space_state.get_rest_info(query)
	if face.is_empty():
		return 0.0
	var way: Vector3 = _game.player.state.velocity.slide(Vector3.UP).normalized()
	return absf(way.dot((face.normal as Vector3).slide(Vector3.UP).normalized()))


func _place(kind: String, at: Vector3) -> Node3D:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(kind), at + Vector3(0.0, 30.0, 0.0))
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	enemy.velocity = Vector3.ZERO
	return enemy


# A ball wedged between two walls, and a body kept on it for longer than any hold's clock, then left alone.
func _lies(hz: int) -> void:
	var spot := _spot("wall")
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 40.0, 2.0)
	var fence := _solid(box, Transform3D(Basis.IDENTITY, spot + Vector3.BACK * (Tuning.RADIUS + 1.0)))
	_game.player.reset_to(spot)
	for i in hz * 2:
		await physics_frame
	var rest: Vector3 = _game.player.ball_position()
	for kind in ["chaser", "ballast_heavy"]:
		var enemy := _place(kind, rest)
		enemy.knockdown(6.0, Vector3.UP, 0.01)
		enemy.global_position = rest + Vector3.UP * (Tuning.RADIUS + enemy.half_height + 0.3)
		var before: Vector3 = _game.player.ball_position()
		var step := 0.0
		var fastest := 0.0
		var held := 0
		var solid_on_it := 0
		for i in int(LIES_S * hz):
			var ball: Vector3 = _game.player.ball_position()
			enemy.global_position.x = ball.x
			enemy.global_position.z = ball.z
			await physics_frame
			if not is_instance_valid(enemy):
				break
			step = maxf(step, _game.player.ball_position().distance_to(ball))
			fastest = maxf(fastest, _game.player.state.velocity.length())
			held += int(_game.player.exceptions.holding(enemy))
			# The body is kept inside the walls too, so for a while it climbs out above the ball and is clear of it.
			solid_on_it += int(not _game.player.exceptions.holding(enemy) and _game.player.exceptions.way_out_of(enemy) != Vector3.ZERO)
		var gone := 0
		while _game.player.exceptions.holding(enemy) and gone < hz * 3:
			await physics_frame
			gone += 1
		var label := "%d Hz, a %s kept on a wedged ball for %.1f s: " % [hz, kind, LIES_S]
		_t.check(label + "the ball is not moved", step < 0.05 and _game.player.ball_position().distance_to(before) < 0.3 and fastest < SLACK,
			"one step %.3f m, all %.2f m, %.2f m/s" % [step, _game.player.ball_position().distance_to(before), fastest])
		_t.check(label + "it gave way all the while and is off within a second", solid_on_it == 0 and held > 2 * hz and gone < hz,
			"held %.2f s, then %.2f s, %d ticks solid on it" % [float(held) / hz, float(gone) / hz, solid_on_it])
	fence.free()


# A machine that stands in a resting ball, between it and a wall or in a corner. It cannot step back, so it comes out past the ball.
func _cornered(hz: int) -> void:
	for kind: String in ["lobber", "chaser", "ballast_heavy"]:
		for corner: bool in [false, true]:
			var spot := _spot("open")
			_game.player.reset_to(spot)
			var enemy := _place(kind, spot)
			var box := BoxShape3D.new()
			box.size = Vector3(30.0, 40.0, 1.0)
			var deep: float = enemy.radius + 0.3
			var walls := [_solid(box, Transform3D(Basis.IDENTITY, spot + Vector3.BACK * (deep + enemy.radius + 0.6)))]
			var off := Vector3.BACK * deep
			if corner:
				walls.append(_solid(box, Transform3D(Basis(Vector3.UP, PI * 0.5), spot + Vector3.RIGHT * (deep + enemy.radius + 0.6))))
				off = (Vector3.BACK + Vector3.RIGHT) * deep * 0.7
			for i in hz:
				await physics_frame
			var rest: Vector3 = _game.player.ball_position()
			var at := rest + off
			enemy.global_position = Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + enemy.half_height + 0.02, at.z)
			enemy.velocity = Vector3.ZERO
			enemy.steps_off_ball()
			var gone := 0
			var jolt := 0.0
			while _game.player.exceptions.holding(enemy) and gone < hz * 3:
				var had: Vector3 = _game.player.state.velocity
				await physics_frame
				gone += 1
				jolt = maxf(jolt, _game.player.state.velocity.distance_to(had))
			for i in 5:
				var had: Vector3 = _game.player.state.velocity
				await physics_frame
				jolt = maxf(jolt, _game.player.state.velocity.distance_to(had))
			_t.check("%d Hz, a %s between the ball and a %s: it is off within a second" % [hz, kind, "corner" if corner else "wall"],
				gone > 1 and gone < hz, "%.2f s" % (float(gone) / hz))
			_t.check("%d Hz, a %s between the ball and a %s: no step jolts the ball" % [hz, kind, "corner" if corner else "wall"],
				jolt < 0.5, "%.2f m/s" % jolt)
			for wall in walls:
				wall.free()


func _rammed(kind: String, speed: float, feet: float, hz: int) -> void:
	var spot := _spot("open")
	_game.player.reset_to(spot)
	var enemy := _place(kind, spot)
	enemy.knockdown(2.0, Vector3.UP, 0.01)
	var apart := 7.0
	var arrives: float = (apart - Tuning.RADIUS - enemy.radius) / speed
	var ground: float = _game.ctx.terrain.height(spot.x, spot.z + apart)
	enemy.global_position = Vector3(spot.x, ground + enemy.half_height + feet + (0.5 * Enemy.GRAVITY * arrives * arrives if feet > 0.0 else 0.02), spot.z + apart)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	_struck.clear()
	var before: float = enemy.hp
	var deepest := -INF
	for i in int(0.7 * hz):
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		deepest = maxf(deepest, _game.ctx.terrain.height(at.x, at.z) - at.y)
	var rams := int(_struck.get(enemy.get_instance_id(), 0))
	var after: Vector3 = _game.player.state.velocity
	print("RAM %d %s %.0f m/s feet=%.1f rams=%d damage=%.1f after=%.1f (%.1f ahead) deepest=%.2f" % [
		hz, kind, speed, feet, rams, before - enemy.hp, Vector2(after.x, after.z).length(), after.z, deepest])
	_t.check("%d Hz, %s, feet %.1f m up: a ram at %.0f m/s counts" % [hz, kind, feet, speed], rams >= 1 and before > enemy.hp,
		"%d rams, %.1f damage" % [rams, before - enemy.hp])

