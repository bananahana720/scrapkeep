# smoke: solo fixed-fps=90 timeout=300s
extends "res://tests/warden_fall_clear_test.gd"

# What stands on the Crown before, between and after its fights, in the whole game. The Warden sits in a cup before the
# fight begins. The stone of the opened spire and of its road never closes round a ball. A new try finds the spire
# whole, and a run continued after the win finds it open, with its road. `-- part=cups` runs one part alone.
# `--plant-stands` keeps the road up before a ball from its side, and the part `flank` has to see it.
# `--plant-in-the-gates` lets the road rise wherever the ball is, and the part `gates` has to see it.

const Continued := preload("res://tests/support/continued_run.gd")
const Picture := preload("res://tests/support/picture_body.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const Augments := preload("res://src/movement/augments.gd")
const PARTS := ["cups", "rim", "tops", "left", "leg", "fast", "flank", "gates", "again"]
# A ball at rest that nothing pushes stays this near to where it was put.
const STILL_M := 0.3
# Where the west leg comes up, near its corner.
const IN_LEG := Vector3(-14.6, 0, 5.9)
const FAST := 55.0
# A ball this fast is nearly at the arches when the park counts the win.
const FASTEST := 75.0
# Air and the ground change a rolling ball less than this in one tick.
const KICK := 6.0
const HOOK_M := 24.0
# His palm without the fingers.
const PALM_M := 4.0
# A ball that flies at a cup from outside, and where it meets the ribs: so far from the cup's middle and above its foot.
const FLIGHT := 25.0
const FLIGHT_FROM_M := 11.0
const RIM_SIDES := 16
const RIM_AT := Vector2(5.6, 2.6)
# So high the road lifts a ball that comes to it at 26 m/s.
const LIFT_M := 2.0
# A ball that comes at the road from its side: where it would meet it beyond the near edge, from which way, what it may
# be thrown up at most, and what it keeps.
const MEETS_M := [2.0, 4.5, 9.0]
const FROM_DEG := [35.0, 90.0]
const THROWN_MPS := 3.0
const KEEPS := 0.9
const SIDE_M := 8.0

# A ball on the tip of a closed cup has sunk this far in this time under full drive, whichever way it goes. It comes
# down on the tip from one of these heights.
const SUNK_M := 1.0
const OFF_S := 0.5
const FALLS_M := [0.2, 2.0]
const WAYS := 8
# The most a solid may lie beside what is drawn.
const BESIDE_M := 0.4

var _c
var _drive := Intent.Scripted.new()


func _run() -> void:
	_t = T.new("crown_spire_left_test")
	var wanted := PARTS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("part="):
			wanted = [arg.trim_prefix("part=")]
	_c = Continued.new(self, "crown_spire_left_test")
	await _c.start(CROWN)
	_take(_c.game)
	var ended := 0
	for part in wanted:
		await call("_" + part)
		ended += 1
	_t.eq("every part ran to its end", ended, wanted.size())
	_c.close()
	quit(_t.verdict())


func _take(game) -> void:
	_game = game
	_ball_m = _game.player.tuning.RADIUS
	_game.run.set_max_hp(99999.0)
	_query.shape = _probe


func _park() -> void:
	_game.ctx.calm = false
	_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
	for i in 30:
		await physics_frame


func _alone() -> void:
	_game.ctx.calm = true
	for enemy in get_nodes_in_group("enemy"):
		if enemy != _game.flow.warden:
			enemy.queue_free()


func _begin() -> void:
	var field = _game.world.strike_field()
	for i in 90 * 8:
		if field.relay != null:
			break
		_game.player.reset_to(_on_ground(Vector3(0, 0, 415)), Vector3.BACK)
		await physics_frame
	_t.check("the fight begins", field.relay != null)
	_alone()


func _hits_in(count: int) -> void:
	for hit in count:
		await _hit(_game.flow.warden, _game.world.strike_field(), Vector3.BACK.rotated(Vector3.UP, hit * 2.4), 24.0, "hit %d" % (hit + 1))


# The ball has the bolt and lies where it took it.
func _with_bolt() -> void:
	var field = _game.world.strike_field()
	for i in 90 * 25:
		if field.relay.source.is_finite():
			_game.player.reset_to(_on_ground(field.relay.source), Vector3.BACK)
			if field.carry.seconds_left() > 0.0:
				return
		await physics_frame


func _touches(at: Vector3, radius: float) -> Array:
	_probe.radius = radius
	_query.collision_mask = 1
	_query.transform = Transform3D(Basis.IDENTITY, at)
	return _game.get_world_3d().direct_space_state.intersect_shape(_query, 32).map(func(found): return found.collider)


func _piece(part: String) -> MeshInstance3D:
	return _game.world.terrain.park_rows(CROWN).landmark.find_child("landmark_spire_" + part, true, false)


func _whole() -> bool:
	return _piece("foot").is_visible_in_tree() and _piece("crack").is_visible_in_tree() and absf(_piece("left").global_basis.y.x) < 0.01


func _cups() -> void:
	await _park()
	var warden = _game.flow.warden
	_t.check("(premise) nobody has woken him", not _game.flow.engaged() and is_instance_valid(warden))
	_alone()
	var cups := root.find_children("Cage", "MeshInstance3D", true, false).filter(func(cup):
		return cup.is_visible_in_tree() and warden.spec.path.any(func(post): return cup.global_position.distance_to(Vector3(post[0], post[1], post[2])) < 7.0))
	_t.eq("a cup stands on each of his posts before the fight", cups.size(), 3)
	if cups.size() != 3:
		return
	var low := INF
	for view: MeshInstance3D in warden.get_node("HeroWarden").find_children("Body", "MeshInstance3D", true, false):
		for point in Picture.points(view):
			if _flat(point - warden.global_position).length() < PALM_M:
				low = minf(low, point.y)
	cups.sort_custom(func(a, b): return a.global_position.distance_to(warden.global_position) < b.global_position.distance_to(warden.global_position))
	var rim: float = (cups[0].global_transform * cups[0].get_aabb()).end.y
	_t.check("his palm lies in his", low <= rim + 0.1 and _flat(cups[0].global_position).distance_to(_flat(warden.global_position)) < 1.0, "palm from %.2f, rim at %.2f" % [low, rim])
	var necks := cups.map(func(cup): return cup.owner.get_node("Neck")).map(func(neck): return neck.global_transform * neck.get_aabb())
	_t.check("and every cup stands on the stone of its post", necks.all(func(neck): return _touches(neck.get_center() + Vector3.DOWN * neck.size.y * 0.5, 0.3).any(
		func(body): return str(body.get_path()).contains("perch_spire"))))
	# The waist of a cup, where its ribs stand closest.
	var waist := func(cup: Node3D) -> bool: return _touches(cup.global_position + Vector3(0, 0.6, 0), 2.6).any(func(body): return cup.owner.is_ancestor_of(body))
	_t.check("an empty cup is solid", waist.call(cups[1]) and waist.call(cups[2]))
	_t.check("the one he sits in lets the hook and the ball to him", not waist.call(cups[0]))
	var hooked := 0
	for k in 8:
		var from := _on_ground(warden.global_position + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * HOOK_M)
		var aim: Dictionary = Augments.grapple_target(_game.get_world_3d().direct_space_state, from, from.direction_to(warden.global_position + Vector3.UP), from, 60.0, 0.0,
			Augments.WORLD_MASK | Augments.ENEMY_MASK)
		hooked += int(aim.get("body") == warden)
	_t.eq("a hook from the ground takes him from every side", hooked, 8)
	var paint: Array = cups.map(func(cup): return cup.get_surface_override_material(0))
	_game.ctx.calm = false
	await _begin()
	_t.check("the fight leaves the cups as they are painted", not null in paint and cups.map(func(cup): return cup.get_surface_override_material(0)) == paint)


# A ball flies at an empty cup from sixteen sides, at its ribs and between them. It may bounce or drop, but it never comes through.
func _rim() -> void:
	await _park()
	# A ball this near would wake him, and he would hop onto this very cup.
	_game.flow.hold_warden()
	_alone()
	var normal := Engine.physics_ticks_per_second
	var post: Array = _game.flow.warden.spec.path[1]
	var cup: Node3D = root.find_children("Cage", "MeshInstance3D", true, false).filter(func(cage):
		return cage.is_visible_in_tree() and Vector2(cage.global_position.x - post[0], cage.global_position.z - post[2]).length() < 1.0)[0]
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var through := []
		var met := 0
		for k in RIM_SIDES:
			var way := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / RIM_SIDES + 0.2)
			var seconds := (FLIGHT_FROM_M - RIM_AT.x) / FLIGHT
			var g: float = _game.ctx.tuning.f("gravity")
			var from := cup.global_position - way * FLIGHT_FROM_M + Vector3.UP * RIM_AT.y
			_game.player.reset_to(from, way * FLIGHT + Vector3.UP * g * seconds * 0.5)
			var far := -INF
			var slowest := INF
			for i in roundi(hz * 0.7):
				await physics_frame
				far = maxf(far, (_game.player.shown_position() - cup.global_position).dot(way))
				slowest = minf(slowest, _game.player.state.velocity.dot(way))
			met += int(slowest < FLIGHT * 0.5)
			if far > 0.0:
				through.append("%d deg came %.1f m past the middle" % [k * 360 / RIM_SIDES, far])
		_t.check("an empty cup throws a flying ball off, %d Hz" % hz, met == RIM_SIDES and through.is_empty(), "%d of 16 stopped; %s" % [met, "; ".join(through)])
	Engine.physics_ticks_per_second = normal
	_t.check("(premise) he never came near that cup", not _game.flow.engaged() and _game.flow.warden.global_position.distance_to(cup.global_position) > 30.0)


# A closed cup holds no ball. It is drawn where it is solid.
func _tops() -> void:
	await _park()
	_game.flow.hold_warden()
	_alone()
	var normal := Engine.physics_ticks_per_second
	var posts: Array = _game.flow.warden.spec.path
	for i in [1, 2]:
		var cup := _cup_at(Vector3(posts[i][0], posts[i][1], posts[i][2]))
		var beside := _beside(cup)
		_t.check("the closed cup of post %d is solid where it is drawn" % i, beside <= BESIDE_M, "%.2f m beside" % beside)
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _rolls_off(cup, "post %d, %d Hz" % [i, hz])
	Engine.physics_ticks_per_second = normal


func _cup_at(post: Vector3) -> Node3D:
	return root.find_children("Cage", "MeshInstance3D", true, false).filter(func(cage):
		return cage.is_visible_in_tree() and _flat(cage.global_position).distance_to(_flat(post)) < 1.0)[0]


func _rolls_off(cup: Node3D, name: String) -> void:
	var tip: Vector3 = (cup.owner.find_child("Tip", true, false) as MeshInstance3D).global_transform * Vector3(0, 0.35, 0)
	var source = _game.player.source
	_game.player.source = _drive
	var slowest := 0.0
	var met := 0
	for k in WAYS:
		_drive.hold = {}
		_game.player.reset_to(tip + Vector3.UP * (_ball_m + FALLS_M[k % FALLS_M.size()]))
		await physics_frame
		_drive.hold = {"move": _stick(Vector3.FORWARD.rotated(Vector3.UP, TAU * k / WAYS))}
		var touched := -1
		for i in Engine.physics_ticks_per_second * 3:
			await physics_frame
			var at: Vector3 = _game.player.shown_position()
			if touched < 0 and _game.player.state.on_floor() and at.y < tip.y + _ball_m + 0.25:
				touched = i
			if touched >= 0 and at.y < tip.y + _ball_m - SUNK_M:
				met += 1
				slowest = maxf(slowest, float(i - touched) / Engine.physics_ticks_per_second)
				break
	_drive.hold = {}
	_game.player.source = source
	_t.check("no ball stays on a closed cup, %s" % name, met == WAYS and slowest <= OFF_S, "%d of %d rolled off, the slowest in %.2f s" % [met, WAYS, slowest])


# The stick that drives the ball this way on the ground.
func _stick(way: Vector3) -> Vector2:
	var best := Vector2.ZERO
	var most := -INF
	for i in 32:
		var stick := Vector2.RIGHT.rotated(TAU * i / 32.0)
		var share: float = Rules.level_way({"move": stick}, _game.player.drive_basis).dot(way)
		if share > most:
			most = share
			best = stick
	return best


# How far the outline a ray finds lies beside the drawn outline, at worst, up the whole closed cup.
func _beside(cup: MeshInstance3D) -> float:
	var foot := cup.global_position
	var drawn: Array[Vector3] = []
	for i in cup.mesh.get_surface_count():
		for point in (cup.mesh as ArrayMesh).surface_get_blend_shape_arrays(i)[0][Mesh.ARRAY_VERTEX]:
			drawn.append(cup.global_transform * point - foot)
	for point in Picture.points(cup.owner.find_child("Roof", true, false)):
		drawn.append(point - foot)
	var worst := 0.0
	for point in drawn:
		var out := Vector3(point.x, 0, point.z)
		if point.y < 0.1 or out.length() < 1.5:
			continue
		var query := PhysicsRayQueryParameters3D.create(foot + out.normalized() * 12.0 + Vector3.UP * point.y, foot + Vector3.UP * point.y, 1)
		var hit: Dictionary = _game.get_world_3d().direct_space_state.intersect_ray(query)
		worst = maxf(worst, out.length() - (_flat(hit.position - foot).length() if not hit.is_empty() else 0.0))
	# And nothing solid stands out past the outermost drawn point near its height.
	for step in range(1, 7):
		var high := float(step)
		var solid := 0.0
		for k in 16:
			var side := Vector3.BACK.rotated(Vector3.UP, TAU * k / 16.0)
			var hit: Dictionary = _game.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(foot + side * 12.0 + Vector3.UP * high, foot + Vector3.UP * high, 1))
			if not hit.is_empty():
				solid = maxf(solid, _flat(hit.position - foot).length())
		var near := INF
		for a in drawn:
			near = minf(near, Vector2(Vector2(a.x, a.z).length() - solid, a.y - high).length())
		# Between its foot and its tip the roof is one straight slope.
		if high < 3.6:
			worst = maxf(worst, near)
	return worst


# The hand flies off while a ball is in his cup. The ball goes on as it was, and only then the cup closes.
func _left() -> void:
	await _park()
	await _begin()
	var warden = _game.flow.warden
	var post: Vector3 = warden.global_position
	var cup: Node3D = root.find_children("Cage", "MeshInstance3D", true, false).filter(func(cage):
		return cage.is_visible_in_tree() and _flat(cage.global_position).distance_to(_flat(post)) < 1.0)[0]
	var inside := cup.global_position + Vector3(0, 2.6, 0)
	for i in 90 * 12:
		if warden.global_position.distance_to(post) > 25.0:
			break
		_game.player.reset_to(inside)
		await physics_frame
	_t.check("(premise) he has flown off", warden.global_position.distance_to(post) > 25.0)
	_game.player.reset_to(inside, Vector3.BACK * 14.0)
	var slowest := INF
	for i in 60:
		await physics_frame
		slowest = minf(slowest, _flat(_game.player.state.velocity).length())
	var out := _flat(_game.player.shown_position()).distance_to(_flat(post))
	_t.check("a ball in the cup he has left is not caught", slowest > 10.0 and out > 8.0, "slowest %.1f, %.1f m out" % [slowest, out])
	_t.check("then the cup is solid", _touches(cup.global_position + Vector3(0, 0.6, 0), 2.6).any(func(body): return cup.owner.is_ancestor_of(body)))
	await _rolls_off(cup, "his own post")


func _leg() -> void:
	await _park()
	await _begin()
	await _hits_in(1)
	await _with_bolt()
	var relay = _game.world.strike_field().relay
	var warden = _game.flow.warden
	for i in 20:
		if warden.mount_driver.phase == "knocked":
			break
		_game.player.reset_to(_on_ground(relay.destination))
		await physics_frame
	var at := _on_ground(SPIRE + IN_LEG)
	for i in 90 * 4:
		if not _piece("foot").visible:
			break
		_game.player.reset_to(at)
		await physics_frame
	_t.check("(premise) the second hit opens the spire", warden.chunks_left() == 2 and not _piece("foot").visible)
	for i in 60:
		await physics_frame
	var moved: float = _flat(_game.player.shown_position()).distance_to(_flat(at))
	_t.check("the leg that comes up round a ball does not push it", moved < STILL_M, "%.2f m" % moved)
	var out := await _roll(at, 14.0, 90)
	_t.check("the ball rolls out of it", out > LEG_PAST_Z, "reached z %.1f" % out)
	for side: float in [-LEG_X, LEG_X]:
		var far := await _roll(_on_ground(Vector3(side, 0, LEG_FROM_Z)), 26.0, 90 * 2)
		_t.check("then the leg at x %d stops a ball" % side, far < LEG_PAST_Z, "reached z %.1f" % far)


# The last bolt is brought home by a ball faster than the road rises.
func _fast() -> void:
	await _park()
	await _begin()
	await _hits_in(3)
	await _with_bolt()
	_game.player.reset_to(_on_ground(SPIRE + Vector3.FORWARD * 35.0), Vector3.BACK * FAST)
	var before := Vector3.BACK * FAST
	var kick := 0.0
	var kick_at := 0.0
	var shut := 0
	for i in 180:
		await physics_frame
		var ball: Vector3 = _game.player.shown_position()
		var now: Vector3 = _game.player.state.velocity
		if ball.z < 565.0:
			if (now - before).length() > kick:
				kick = (now - before).length()
				kick_at = ball.z
			shut += int(not _touches(ball, _ball_m * 0.6).is_empty())
		before = now
	_t.check("(premise) the fast ball wins", _game.flow.state_name() == "gates", _game.flow.state_name())
	_t.check("the road never closes round it", shut == 0, "%d ticks in the stone" % shut)
	_t.check("nor kicks it", kick < KICK, "%.1f m/s in one tick at z %.1f" % [kick, kick_at])
	await _roads("behind it")


# The road lies down before a ball that comes at its side, and stands again afterwards.
func _flank() -> void:
	await _park()
	await _begin()
	await _hits_in(4)
	for i in 180:
		await physics_frame
	_t.eq("(premise) the last hit is in", _game.flow.state_name(), "gates")
	_alone()
	var relay = _game.world.strike_field().relay
	if "--plant-stands" in OS.get_cmdline_user_args():
		relay.aside_s = 0.0
	var normal := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var up := 0.0
		var least := INF
		for meets: float in MEETS_M:
			for deg: float in FROM_DEG:
				# The road stands before each of them.
				for i in hz * 2:
					_game.player.reset_to(_on_ground(Vector3(0, 0, 440)))
					await physics_frame
				var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(deg))
				var from: Vector3 = SPIRE + Vector3(-SIDE_M, 0, 30.0 + meets) - way * 16.0
				_game.player.reset_to(_on_ground(from), way * 26.0)
				for i in int(hz * 0.1):
					await physics_frame
				var pace: float = _game.player.state.velocity.length()
				for i in int(hz * 0.8):
					await physics_frame
					up = maxf(up, _game.player.state.velocity.y)
				least = minf(least, _game.player.state.velocity.length() / pace)
		_t.check("a ball from the side is not thrown up by the road, %d Hz" % hz, up < THROWN_MPS, "%.1f m/s up" % up)
		_t.check("and keeps its speed, %d Hz" % hz, least > KEEPS, "%.2f of it" % least)
	Engine.physics_ticks_per_second = normal
	await _roads("that lay down before")


# The road never stands in an arch, however far on the ball is.
func _gates() -> void:
	await _park()
	await _begin()
	await _hits_in(3)
	await _with_bolt()
	var relay = _game.world.strike_field().relay
	if "--plant-in-the-gates" in OS.get_cmdline_user_args():
		relay.road_last_m = INF
	_game.player.reset_to(_on_ground(SPIRE + Vector3.FORWARD * 35.0), Vector3.BACK * FASTEST)
	var won_at := -INF
	for i in 180:
		await physics_frame
		if won_at == -INF and not relay.active:
			won_at = (_game.player.shown_position() - SPIRE).z
	_t.check("(premise) the ball is far on when it wins", won_at > 30.0, "%.1f m behind the spire" % won_at)
	for i in 120:
		_game.player.reset_to(_on_ground(Vector3(0, 0, 440)))
		await physics_frame
	var offers: Array = _game.ctx.build.gates.offers
	var shut := []
	for offer in offers:
		for along in range(-12, 13, 2):
			var at: Vector3 = _on_ground(offer["at"] + offer["facing"] * along) + Vector3.UP * 0.3
			if not _touches(at, _ball_m * 0.9).is_empty():
				shut.append("%.0f, %.0f" % [at.x, at.z])
	_t.check("every arch is open from end to end", not offers.is_empty() and shut.is_empty(), "%d arches, stone at %s" % [offers.size(), "; ".join(shut)])
	await _roads("behind a ball that was far on")


func _roads(when: String) -> void:
	for i in 60:
		_game.player.reset_to(_on_ground(Vector3(0, 0, 440)))
		await physics_frame
	var top := 0.0
	_game.player.reset_to(_on_ground(Vector3(0, 0, 485)), Vector3.BACK * 26.0)
	for i in 90 * 2:
		await physics_frame
		var ball: Vector3 = _game.player.shown_position()
		top = maxf(top, ball.y - _on_ground(ball).y)
	_t.check("the road carries a ball, " + when, top > LIFT_M, "%.1f m up" % top)


func _again() -> void:
	await _park()
	await _begin()
	await _hits_in(2)
	_t.check("(premise) the spire is open", not _whole())
	_game.ctx.calm = false
	_game.flow.retry_stage()
	for i in 60:
		await physics_frame
	_t.check("a new try finds the spire whole", _whole())
	_t.check("and its crack without the paint of the fight", _piece("crack").material_override == null)
	await _begin()
	await _hits_in(4)
	for i in 270:
		await physics_frame
	_t.eq("(premise) the way out is open", _game.flow.state_name(), "gates")
	_game.ctx.calm = false
	_game.flow.keep_now()
	_t.check("the run goes on after the win", await _c.again())
	_take(_c.game)
	for i in 120:
		await physics_frame
	_alone()
	_t.check("its spire stands open", not _piece("foot").is_visible_in_tree() and not _piece("crack").is_visible_in_tree()
		and _piece("left").global_basis.y.x < -0.15 and _piece("right").global_basis.y.x > 0.15)
	await _roads("after Continue")
	for side: float in [-LEG_X, LEG_X]:
		var far := await _roll(_on_ground(Vector3(side, 0, LEG_FROM_Z)), 26.0, 90 * 2)
		_t.check("the leg at x %d stops a ball after Continue" % side, far < LEG_PAST_Z, "reached z %.1f" % far)
	await _park()
	_t.check("the next visit finds the spire whole", _whole())
