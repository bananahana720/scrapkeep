# smoke: solo fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_company_rig.gd"
@warning_ignore_start("unsafe_method_access", "untyped_declaration", "return_value_discarded", "unsafe_cast", "unused_parameter", "shadowed_variable")
# guards: src/world/director.gd call_off on_the_way

# The machines are the price of a stay (src/world/stay_place.gd), so they have to come: in every park with a place, at
# every step, in a park that is already full, and again when the ball stood where they wanted to land. A step nobody can
# come for is not raised. When the next wave comes: stay_waves_test.

const RING_M := 45.0
const FAST_MPS := 30.0
const Shares := preload("res://tests/support/shares.gd")
# Told over two files, each with parks of its own. In each there is one with a place to stay.
const FILES := ["stay_company_test", "stay_company_late_test"]
const STAGES := [[1, 2, 3, 4, 5], [6]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start(Shares.suite(self))
	var share := Shares.mine(self, FILES)
	if share == 0:
		Shares.all_there(t, FILES, STAGES.size())
		t.eq("the files together play every park", STAGES[0] + STAGES[1], range(1, 7))
	var parks := 0
	for stage: int in STAGES[share]:
		# A park without a row has no place, and loading it takes longer than all its checks.
		if StayPlace.rows_in(g.ctx.terrain.map_for(stage).park).is_empty():
			continue
		await _enter(stage, false)
		t.check("stage %d: its place stands" % stage, _place() != null)
		parks += 1
		await _full_park(stage)
		await _missed(stage)
		await _rolling(stage)
		await _nobody(stage)
		await _crowded(stage)
	t.eq("one of these parks has a place to stay", parks, 1)
	g.free()
	quit(t.verdict())


# Ordinary machines round the ball until the director sends no more of them, or up to a number.
func _fill(ball: Vector3, most: int = g.world.director.cap()) -> void:
	for i in most * 2:
		if g.world.director_held() >= most:
			return
		var way := Vector2.from_angle(i * 2.4) * RING_M
		var spot := _on_ground([ball.x + way.x, ball.z + way.y])
		if spot.y > g.ctx.terrain.map().sky_below():
			g.ctx.spawner.spawn_enemy("chaser", spot + Vector3.UP * 2.0)


func _full_park(stage: int) -> void:
	var at := await _beside(stage)
	_fill(at)
	t.check("stage %d: the park is full" % stage, g.world.director_held() >= g.world.director.cap(),
		"%d of %d" % [g.world.director_held(), g.world.director.cap()])
	var most := 0
	for step in range(1, _place().steps() + 1):
		var group := _of(step)
		t.check("stage %d: step %d is raised in a full park" % [stage, step], _place().raise() and _place().step == step)
		_fill(at)
		var took := await _hold(at, _hz(), COME_S, func(): return _came(step).size() >= int(group.count))
		var kinds := _came(step).map(func(enemy): return enemy.kind)
		t.eq("stage %d: step %d brings its machines to a full park" % [stage, step], kinds, range(int(group.count)).map(func(_i): return group.kind))
		t.check("stage %d: and step %d brings them soon" % [stage, step], took >= 0.0, "%.2f s" % took)
		most = maxi(most, get_nodes_in_group("enemy").size())
	# The Warden is one of them. The ordinary ones are filled up to the limit again before every step lands.
	print("MOST stage %d: %d machines alive at once with every step up, the limit for the ordinary ones is %d" % [stage, most, g.world.director.cap()])


# The ball stands where the first of them would land until it is given up.
func _missed(stage: int) -> void:
	var at := await _beside(stage)
	var director = g.world.director
	_place().raise()
	var count := int(_of(1).count)
	var spot: Vector2 = director.arrivals[0].at
	await _hold(_on_ground([spot.x, spot.y]) + Vector3.UP * 1.2, _hz(), 1.1, func(): return false)
	t.check("stage %d: a machine does not land on the ball" % stage, _came(1).size() < count, "%d of %d" % [_came(1).size(), count])
	await _hold(at, _hz(), COME_S, func(): return _came(1).size() >= count)
	t.eq("stage %d: and is sent again" % stage, _came(1).size(), count)


# A ball at speed towards the machines' place: they land beside where it will be, not where it runs into them.
func _rolling(stage: int) -> void:
	var at := await _beside(stage)
	var way: Vector2 = _place().way(_of(1), Vector2(at.x, at.z)) * FAST_MPS
	g.player.reset_to(at, Vector3(way.x, 0, way.y))
	await physics_frame
	await physics_frame
	_place().raise()
	var ball: Vector3 = g.player.shown_position() + g.player.planar_velocity()
	var gaps: Array = g.world.director.arrivals.map(func(a): return a.at.distance_to(Vector2(ball.x, ball.z)))
	t.check("stage %d: they do not land in the way of a fast ball" % stage, gaps.size() == int(_of(1).count)
		and gaps.min() >= g.world.director.MIN_GAP - 1.0, str(gaps))


func _nobody(stage: int) -> void:
	var at := await _beside(stage)
	var director = g.world.director
	var field: Rect2 = director.play_rect
	director.play_rect = Rect2()
	t.check("stage %d: a step whose machines find no ground is not raised" % stage, not _place().raise() and _place().step == 0
		and director.risk_beacons == 0 and director.arrivals.is_empty(), "step %d" % _place().step)
	director.play_rect = field
	var first: String = _of(1).kind
	for home in director.homes:
		if home.enemy == first:
			director.break_home(home.id)
	_place().raise()
	await _hold(at, _hz(), COME_S, func(): return _came(1).size() >= int(_of(1).count))
	t.check("stage %d: with the camp of its kind broken another kind comes" % stage, _came(1).size() == int(_of(1).count)
		and _came(1).all(func(enemy): return enemy.kind != first), str(_came(1).map(func(enemy): return enemy.kind)))
	for kind in director.KIND_NAMES:
		director.homes.append({"id": "last_" + kind, "enemy": kind, "broken": false, "stops_kind": true})
		director.break_home("last_" + kind)
	t.check("stage %d: and with every camp broken nobody is left to raise it for" % stage, not _place().can_raise() and not _place().raise()
		and _place().step == 1)


func _living() -> int:
	return g.get_tree().get_nodes_in_group("enemy").filter(func(enemy) -> bool: return not enemy.is_queued_for_deletion() and not (enemy.has_method("is_dead") and enemy.is_dead())).size()


# So many machines that nobody more may come: the hit raises nothing, and the ordinary ones on their way still come.
func _crowded(stage: int) -> void:
	var at := await _beside(stage)
	var director = g.world.director
	director.arrivals.clear()
	var asked: int = director.request_arrivals("chaser", 3, Vector2(at.x, at.z), Vector2.RIGHT)
	# Who stays asked for more, so a park is full for a hit only that many over its own limit. The machines are counted
	# here: director_held() stops at the park's own limit.
	var most: int = director.total_cap() + StayPlace.STAY_MORE
	_fill(at, director.total_cap())
	for i in most * 2:
		if _living() >= most:
			break
		var spot := _on_ground([at.x + cos(i * 2.4) * (RING_M + 6.0), at.z + sin(i * 2.4) * (RING_M + 6.0)])
		if spot.y > g.ctx.terrain.map().sky_below():
			g.ctx.spawner.spawn_enemy("chaser", spot + Vector3.UP * 2.0)
	t.check("stage %d: the park holds all it can" % stage, asked > 0 and _living() >= most,
		"%d of %d, %d on their way" % [_living(), most, asked])
	t.eq("stage %d: and its machines would still come" % stage, director.kind_that_comes([_of(1).kind]), _of(1).kind)
	t.check("stage %d: a hit in a park that holds all it can raises nothing" % stage, not _place().can_raise() and not _place().raise() and _place().step == 0)
	t.eq("stage %d: and the ordinary machines on their way still come" % stage, director.arrivals.size(), asked)
