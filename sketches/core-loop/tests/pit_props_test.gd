extends SceneTree
# guards: src/presentation/camp_surfaces.gd dress_rock
# guards: src/world/enemy_camp_bodies.gd dress_rock set_rock_applier
# smoke: fixed-fps=15 timeout=360s

# The mine's falling loads on a small test ground, with the real ball, the real physics tick and real enemies.
# 1. Each of the five loads, knocked out at two speeds: the ball keeps at least KEEP of its speed half a
#    second after the last hold goes, the load comes down, what stood under it dies, its nest is flattened.
# 2. Planted fault: a break that stops the ball turns check 1 red.
# 3. What broke stays broken over a retry and is whole again when the stage is entered afresh.
# 4. Each load dropped on a resting ball, twelve places each: the ball is not inside it and can roll away.
# 5. The same end at 60, 90 and 120 Hz.
# 6. The rail cart leaves by itself or when its chocks go, and takes no speed from a ball it passes or lies in front of.
# 7. The rail cart throws the same puffs at 60, 90 and 120 Hz and in slow motion, and none while the ball is far off.
#    Two carts side by side never hold more than half of the dust clouds, and still raise dust.
# 8. Two carts reach the same place in one step: what the first one kills the second leaves alone, and what comes
#    into being at the first blow the second one hits.
# PLANT --plant-puffs -> [the same puffs at 120 Hz], [the same puffs at a fifth of the speed]: (7) a puff is found by looking one 60 Hz tick back, whatever the tick is
# PLANT --plant-far -> [a cart far from the ball throws none]: (7) the far ball is near after all
# PLANT --plant-share -> [two carts leave half of the clouds free]: (7) a cart no longer looks how many clouds are in the air
# PLANT --plant-stale -> [two carts in one step: the dead one is hit once, the newcomer by the second cart]: (8) the carts keep one list for the whole step, whatever the first one did

const Game := preload("res://src/game.gd")
const Ground := preload("res://tests/support/pit_falls_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const Director := preload("res://src/world/director.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const T := preload("res://tests/support/t.gd")

const GROUND := "res://tests/support/pit_falls_ground.json"
const STAGE := 3
const KEEP := 0.85
const SPEEDS := [12.0, 28.0]
const LOADS := ["lip_cart", "deck", "bin", "brow", "rick"]
const DECK_Z := -40.0

var _t
var _game
var _rows := {}


class StubState:
	var velocity := Vector3.ZERO


class StubPlayer extends RefCounted:
	var state := StubState.new()
	var at := Vector3(0, 500, 0)

	func shown_position() -> Vector3:
		return at

	func shift_to(point: Vector3) -> void:
		at = point


class PuffLog extends Destructibles:
	var at: Array[Vector3] = []

	func raise_dust(where: Vector3, _half: Vector3, _kind: String, _dir := Vector3.FORWARD, _speed := 10.0, _most := 10, _clear_ball := false) -> void:
		at.append(where)


func _initialize() -> void:
	_t = T.new("pit_props_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	var ground := Ground.new(GROUND)
	if not _t.check("test ground passes the park schema", ground.ok, str(ground.errors)):
		quit(_t.verdict())
		return
	_game.ctx.terrain.maps[STAGE - 1] = ground
	# The director reads nests from the stage's park by name, so hand it the test ground's.
	Director.use_park("park_pit", ground)
	for row in ground.park.fall_rows:
		_rows[row.id] = row
	_check_schema()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)
	await _check_cover()

	for load_id in LOADS:
		for speed: float in SPEEDS:
			await _check_break(load_id, speed)
	await _check_slam()
	await _check_planted_stop()
	await _check_retry()
	await _check_rail()
	for load_id in LOADS:
		await _check_resting(load_id)
	await _check_rates()
	_check_puffs()
	_check_two_carts()
	_game.queue_free()
	Director.release_parks()
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _fresh() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(4)


func _falls() -> Node:
	return _game.world.falls


func _dest() -> Node:
	return _game.ctx.destructibles


func _ground_y(x: float, z: float) -> float:
	return _game.ctx.terrain.height(x, z)


func _on_ground(x: float, z: float, lift := 1.05) -> Vector3:
	return Vector3(x, _ground_y(x, z) + lift, z)


func _check_schema() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GROUND))
	var bad := park.duplicate(true)
	bad.fall_rows[0].falls_on = "nobody"
	bad.fall_rows[1].kind = "piano"
	bad.fall_rows[2].typo = 1
	var found := ParkSchema.describe(ParkSchema.validate(bad))
	_t.check("schema refuses an unknown nest, kind and field", found.contains("nobody") and found.contains("piano") and found.contains("typo"), found)


# The camera can end up behind what falls, so every mesh of a load has to open around the pilot.
func _check_cover() -> void:
	await _fresh()
	var meshes: Array = _falls().find_children("*", "MeshInstance3D", true, false)
	var shut := meshes.filter(func(mesh: MeshInstance3D) -> bool: return mesh.mesh != null and not mesh.is_in_group(HordeCover.HULL_GROUP))
	_t.check("every mesh of a load opens around the pilot", not meshes.is_empty() and shut.is_empty(), "%d of %d do not" % [shut.size(), meshes.size()])
	var rock := 0
	var painted := 0
	for mesh: MeshInstance3D in meshes:
		if not String(mesh.owner.scene_file_path if mesh.owner != null else mesh.scene_file_path).contains("pit_shored_brow"):
			continue
		for i in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_material(i).resource_name not in ["rock", "world_rock", "world_rock_loose"]:
				continue
			rock += 1
			var drawn := mesh.get_active_material(i)
			if drawn == null or drawn.resource_name not in ["world_rock", "world_rock_loose"]:
				painted += 1
	_t.check("the brow and what falls of it are the mine's own rock", rock > 0 and painted == 0, "%d of %d rock surfaces are not" % [painted, rock])


# A crew that stands still where it is put, so the check is about what falls on it.
func _crew(at: Vector3) -> Node:
	var enemy: Node = _game.ctx.spawner.spawn_enemy("chaser", at + Vector3.UP * 0.9)
	enemy.set_physics_process(false)
	return enemy


func _dead(enemy: Variant) -> bool:
	return not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead())


## Where to start and which way, so that a ball at `speed` takes the last hold of a load.
## Holds a single pass cannot reach are knocked out first, away from the ball.
func _approach(load_id: String, speed: float) -> Dictionary:
	var lead := 3.0 + speed * 0.12
	match load_id:
		"lip_cart":
			return {"from": Vector3(-120.0, 0.0, -209.0 - lead), "dir": Vector3.BACK, "first": []}
		"deck":
			return {"from": Vector3(-6.5 - lead, 0.0, DECK_Z + 21.0), "dir": Vector3.RIGHT,
				"first": ["prop0", "prop1", "prop2", "prop3"]}
		"bin":
			return {"from": Vector3(86.15 - lead, 0.0, -135.0 + 3.85), "dir": Vector3.RIGHT, "first": []}
		"brow":
			return {"from": Vector3(161.6 - lead, 0.0, -197.5 + 1.75), "dir": Vector3.RIGHT, "first": []}
	return {"from": Vector3(-210.0 - lead, 0.0, -205.0), "dir": Vector3.RIGHT, "first": []}


func _strike_part(load_id: String, name: String) -> void:
	var id := "fall_%s_%s" % [load_id, name]
	_dest().hit_piece(id, "ram", 1000.0, _dest().bounds_of(id).get_center(), Vector3.FORWARD, 14.0)


func _under_points(load_id: String) -> Array:
	# Read before the fall: a cart lands at its nest's post, the heap forms ahead of the bin.
	var rest: Vector3 = _falls().rest_of(load_id)
	match load_id:
		"lip_cart":
			return [_on_ground(-118.5, -150.0, 0.0), _on_ground(-121.5, -149.0, 0.0)]
		"deck":
			return [Vector3(2.0, _ground_y(2.0, DECK_Z + 8.0), DECK_Z + 8.0), Vector3(-3.0, _ground_y(-3.0, DECK_Z + 16.0), DECK_Z + 16.0)]
		"bin":
			return [rest + Vector3(2.0, 0, 1.0), rest + Vector3(-2.5, 0, -1.0)]
		"brow":
			return [_on_ground(168.0, -192.5, 0.0), _on_ground(173.0, -192.5, 0.0)]
	# On the bench below, in the logs' way.
	return [Vector3(-210.0, _ground_y(-210.0, -175.0), -175.0)]


const HOMES := {"lip_cart": "under_cart", "deck": "under_deck", "bin": "under_bin"}


func _drive(load_id: String, speed: float) -> Dictionary:
	var plan := _approach(load_id, speed)
	for name: String in plan.first:
		_strike_part(load_id, name)
	var from: Vector3 = plan.from
	var dir: Vector3 = plan.dir
	_game.player.reset_to(_on_ground(from.x, from.z), dir * speed)
	var before := speed
	var flat := func() -> float: return Vector2(_game.player.state.velocity.x, _game.player.state.velocity.z).length()
	var gone := false
	for i in 240:
		var was: float = flat.call()
		await physics_frame
		if _falls().state_of(load_id) != "held":
			before = was
			gone = true
			break
	await _ticks(45)
	return {"gone": gone, "before": before, "after": flat.call()}


func _check_break(load_id: String, speed: float) -> void:
	await _fresh()
	var tag := "%s at %d" % [load_id, int(speed)]
	_t.check("%s: it stands at the start" % tag, _falls().state_of(load_id) == "held", _falls().state_of(load_id))
	if HOMES.has(load_id):
		_t.check("%s: its nest stands at the start" % tag, _game.world.director.home_live(HOMES[load_id]))
	var crew: Array = []
	for point: Vector3 in _under_points(load_id):
		crew.append(_crew(point))
	var spared := _crew(_on_ground(40.0, -120.0, 0.0))
	await _ticks(2)
	var got := await _drive(load_id, speed)
	_t.check("%s: the ball takes the last hold" % tag, got.gone, "state %s parts %s" % [_falls().state_of(load_id), str(_dest().break_order())])
	_t.check("%s: the ball keeps its speed" % tag, got.after >= got.before * KEEP, "before %.1f after %.1f" % [got.before, got.after])
	print("MEASURE %s speed_before %.1f speed_after %.1f" % [tag, got.before, got.after])
	_t.check("%s: it comes down" % tag, await _until(func() -> bool: return _falls().state_of(load_id) == "down"))
	print("MEASURE %s came to rest at %s" % [tag, str(_falls().rest_of(load_id))])
	await _ticks(180 if load_id == "rick" else 3)
	var dead := crew.filter(_dead).size()
	print("MEASURE %s killed %d of %d" % [tag, dead, crew.size()])
	_t.check("%s: what stood under it dies" % tag, dead == crew.size(), "%d of %d" % [dead, crew.size()])
	_t.check("%s: a crew standing clear lives" % tag, not _dead(spared))
	if HOMES.has(load_id):
		_t.check("%s: its nest is flattened" % tag, not _game.world.director.home_live(HOMES[load_id]))
	if load_id == "bin":
		_t.check("%s: a cache sits on the heap" % tag, _dest().state_of("fall_bin_cache") == "intact")


# The other way to a deck: a slam on the planks, which rolling over them must not do.
func _check_slam() -> void:
	await _fresh()
	_game.player.reset_to(Vector3(0.0, 11.1, DECK_Z - 8.0), Vector3.BACK * 14.0)
	await _ticks(90)
	_t.check("rolling over the planks leaves the deck up", _falls().state_of("deck") == "held", "ball %s" % str(_game.player.shown_position()))
	_game.ctx.break_props(Vector3(0.0, 10.5, DECK_Z + 10.0), 6.0, "slam")
	_t.check("a slam on the planks brings the deck down", await _until(func() -> bool: return _falls().state_of("deck") == "down"))


func _check_planted_stop() -> void:
	await _fresh()
	var stop := func(_bounds: AABB) -> void: _game.player.set_velocity_now(Vector3.ZERO)
	_dest().piece_shattered.connect(stop)
	var got := await _drive("lip_cart", 28.0)
	_t.check("planted fault: a break that stops the ball fails the speed check", not got.after >= got.before * KEEP,
		"before %.1f after %.1f" % [got.before, got.after])


func _check_retry() -> void:
	await _fresh()
	_game.player.reset_to(_on_ground(0.0, -300.0), Vector3.ZERO)
	_strike_part("lip_cart", "cart")
	_strike_part("brow", "post0")
	_strike_part("brow", "post5")
	await _until(func() -> bool: return _falls().state_of("lip_cart") == "down")
	_game.flow.retry_stage()
	await _ticks(4)
	_t.check("retry: the cart is still down", _falls().state_of("lip_cart") == "down")
	_t.check("retry: its nest is still flat", not _game.world.director.home_live("under_cart"))
	_t.check("retry: the two knocked posts are still out", _dest().state_of("fall_brow_post0") != "intact"
			and _dest().state_of("fall_brow_post5") != "intact" and _falls().state_of("brow") == "held")
	_strike_part("brow", "post1")
	_strike_part("brow", "post2")
	_t.check("retry: two more posts bring the brow down", await _until(func() -> bool: return _falls().state_of("brow") == "down"))
	await _fresh()
	_t.check("a fresh entry stands it all up again", _falls().state_of("lip_cart") == "held"
			and _falls().state_of("brow") == "held" and _game.world.director.home_live("under_cart"),
		"cart %s brow %s nest live %s" % [_falls().state_of("lip_cart"), _falls().state_of("brow"), str(_game.world.director.home_live("under_cart"))])


func _flat_speed() -> float:
	return Vector2(_game.player.state.velocity.x, _game.player.state.velocity.z).length()


func _check_rail() -> void:
	await _fresh()
	# The track leaves at an angle to (66, 90) and runs straight on from there.
	var end := Vector2(66.0, 90.0 + 160.0 - Vector2(6.0, 30.0).length())
	_t.check("rail: it waits at the start", _falls().state_of("rail") == "held", _falls().state_of("rail"))
	var crew := _crew(_on_ground(66.0, 140.0, 0.0))
	_t.check("rail: it leaves by itself", await _until(func() -> bool: return _falls().state_of("rail") != "held", 400))
	_t.check("rail: it ends at the end of its track", await _until(func() -> bool: return _falls().state_of("rail") == "down")
			and Vector2(_falls().rest_of("rail").x, _falls().rest_of("rail").z).distance_to(end) < 0.1, str(_falls().rest_of("rail")))
	_t.check("rail: it runs over what stands on the track", _dead(crew))
	_game.flow.retry_stage()
	await _ticks(4)
	_t.check("retry: the rail cart is still down", _falls().state_of("rail") == "down")

	# A ball ahead on the track, and the chocks knocked out behind it: the cart goes through.
	await _fresh()
	_game.player.reset_to(_on_ground(66.0, 100.0), Vector3(0, 0, 12))
	_strike_part("rail", "cart")
	await _ticks(2)
	var before := _flat_speed()
	var slowest := before
	for i in 90:
		await physics_frame
		slowest = minf(slowest, _flat_speed())
	_t.check("rail: the cart passing through the ball takes no speed", _falls().state_of("rail") != "held" and slowest >= before * KEEP,
			"before %.1f slowest %.1f" % [before, slowest])
	await _until(func() -> bool: return _falls().state_of("rail") == "down")

	# And into the wreck it leaves.
	_game.player.reset_to(_on_ground(end.x, end.y - 10.0), Vector3(0, 0, 14))
	await _ticks(90)
	_t.check("rail: a ball rolls through the wreck", _game.player.ball_position().z > end.y + 2.0 and _flat_speed() >= 14.0 * KEEP,
			"at %s speed %.1f" % [str(_game.player.ball_position()), _flat_speed()])


func _resting_spots(load_id: String) -> Array:
	var out: Array = []
	var rest: Vector3 = _falls().rest_of(load_id)
	for i in 12:
		var x := float(i % 4)
		var z := float(i / 4)
		match load_id:
			"lip_cart":
				out.append(_on_ground(rest.x - 1.8 + x * 1.2, rest.z - 1.8 + z * 1.8))
			"deck":
				out.append(_on_ground(-6.0 + x * 4.0, DECK_Z + 2.0 + z * 9.0))
			"bin":
				out.append(_on_ground(rest.x - 4.5 + x * 3.0, rest.z - 3.0 + z * 3.0))
			"brow":
				out.append(_on_ground(170.0 + [-7.0, -2.2, 2.6, 7.4][int(x)], -197.5 + [0.6, 3.0, 4.6][int(z)]))
			"rick":
				out.append(_on_ground(-214.0 + x * 2.6, -202.0 + z * 1.4))
	return out


# True when the ball can leave the place it is in: some heading takes it 4 m in a second.
func _rolls_away() -> bool:
	var from: Vector3 = _game.player.ball_position()
	for dir: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
		_game.player.reset_to(from, dir * 12.0)
		await _ticks(60)
		var to: Vector3 = _game.player.ball_position()
		if Vector2(to.x - from.x, to.z - from.z).length() > 4.0:
			return true
	return false


func _check_resting(load_id: String) -> void:
	await _fresh()
	var spots := _resting_spots(load_id)
	var stuck: Array = []
	for i in spots.size():
		await _fresh()
		var spot: Vector3 = spots[i]
		_game.player.reset_to(spot, Vector3.ZERO)
		await _ticks(2)
		var needs: int = _falls().needs_of(load_id)
		var names: Array = _falls().parts_of(load_id)
		if load_id == "lip_cart":
			names = ["fall_lip_cart_cart"]
		for k in needs:
			_strike_part(load_id, String(names[k]).trim_prefix("fall_%s_" % load_id))
		await _until(func() -> bool: return _falls().state_of(load_id) == "down")
		await _ticks(30)
		var ball: Vector3 = _game.player.ball_position()
		var sunk := ball.y < _ground_y(ball.x, ball.z) + 0.6
		if _falls().state_of(load_id) != "down" or sunk or not await _rolls_away():
			stuck.append("%d %s->%s sunk=%s" % [i, str(spot), str(ball), str(sunk)])
	print("MEASURE %s resting ball: %d of %d free" % [load_id, spots.size() - stuck.size(), spots.size()])
	_t.check("%s dropped on a resting ball at twelve places leaves it free" % load_id, stuck.is_empty(), str(stuck))


# The module alone at three physics rates: where everything ends up must not depend on the rate.
func _check_rates() -> void:
	await _fresh()
	var rows: Array = _rows.values()
	var ends := {}
	for hz: float in [60.0, 90.0, 120.0]:
		var pieces := Destructibles.new()
		root.add_child(pieces)
		pieces.build({"destructible_rows": []}, {"no_visuals": true})
		var falls := PitProps.new()
		root.add_child(falls)
		var player := StubPlayer.new()
		player.state.velocity = Vector3(0, 0, 20)
		falls.build(rows, {"height": Callable(_game.ctx.terrain, "height"), "pieces": pieces, "player": player,
			"gravity": _game.ctx.tuning.f("gravity"), "draw": false}, {})
		for load_id in LOADS:
			for part: String in falls.parts_of(load_id).slice(0, falls.needs_of(load_id)):
				pieces.hit_piece(part, "ram", 1000.0, pieces.bounds_of(part).get_center(), Vector3.FORWARD, 14.0)
		for i in int(8.0 * hz):
			falls.step(1.0 / hz)
		var at: Array = []
		for load_id in LOADS:
			at.append(falls.state_of(load_id))
			at.append(falls.rest_of(load_id).snapped(Vector3.ONE * 0.05))
		at.append(falls.state_of("rail"))
		at.append(falls.rest_of("rail").snapped(Vector3.ONE * 0.05))
		at.append(falls.logs_of("rick").map(func(p: Vector3) -> Vector3: return p.snapped(Vector3.ONE * 0.05)))
		ends[hz] = at
		falls.queue_free()
		pieces.queue_free()
	_t.eq("same end at 90 Hz as at 60", ends[90.0], ends[60.0])
	_t.eq("same end at 120 Hz as at 60", ends[120.0], ends[60.0])


# The module as it is, or with one line of it changed when the run asks for that fault.
func _planted(flag: String, line: String, fault: String) -> GDScript:
	if not flag in OS.get_cmdline_user_args():
		return PitProps
	var module: GDScript = PitProps
	_t.eq("the plant finds its line", module.source_code.count(line), 1)
	var kind := GDScript.new()
	kind.source_code = module.source_code.replace(line, fault)
	kind.reload()
	return kind


# Where the cart threw dust on its whole run. The ball rides along beside it, or stays far away.
func _puffs(hz: float, pace: float, far: bool) -> Array[Vector3]:
	var kind := _planted("--plant-puffs", "	if puff != l.data.puff:",
			"	if puff != int((l.t - %f) / RAIL_ORE_EVERY_S):" % (1.0 / Engine.physics_ticks_per_second))
	var pieces := PuffLog.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"no_visuals": true})
	var falls: Node3D = kind.new()
	root.add_child(falls)
	var player := StubPlayer.new()
	falls.build([_rows.rail], {"height": Callable(_game.ctx.terrain, "height"), "pieces": pieces, "player": player,
		"gravity": _game.ctx.tuning.f("gravity"), "draw": false}, {})
	# Halfway along the track, or off to its side by more than the reach.
	player.at = falls.rest_of("rail") + Vector3(PitProps.RAIL_DUST_REACH_M * 2.0 if far else 0.0, 0.0, float(_rows.rail.roll_m) * 0.5)
	var ticks := int(20.0 * hz / pace)
	while falls.state_of("rail") != "down" and ticks > 0:
		ticks -= 1
		falls.step(pace / hz)
	var out := pieces.at
	falls.queue_free()
	pieces.queue_free()
	return out


func _check_puffs() -> void:
	var tick := float(Engine.physics_ticks_per_second)
	var base := _puffs(tick, 1.0, false)
	_t.check("a cart near the ball throws dust", base.size() > 20, str(base.size()))
	for run: Array in [["90 Hz", 90.0, 1.0], ["120 Hz", 120.0, 1.0], ["a fifth of the speed", tick, 0.2]]:
		var got := _puffs(run[1], run[2], false)
		var most := 0.0
		# The last cloud is the wreck's own.
		for i in mini(got.size(), base.size()) - 1:
			most = maxf(most, got[i].distance_to(base[i]))
		# One tick of a cart at its top speed, and the run may end just before or after its last puff.
		_t.check("the same puffs at %s" % run[0], absi(got.size() - base.size()) <= 1 and most < PitProps.RAIL_TOP_MPS / tick + 0.05,
				"%d and %d puffs, %.2f m apart" % [got.size(), base.size(), most])
	var away := _puffs(tick, 1.0, not "--plant-far" in OS.get_cmdline_user_args())
	_t.eq("a cart far from the ball throws none", away.size(), 0)
	_check_share(tick)


# The real pool of clouds, two carts abreast and the ball between them.
func _check_share(tick: float) -> void:
	var half := Destructibles.CAMP_DUST_POOL / 2
	var second: Dictionary = _rows.rail.duplicate(true)
	second.id = "rail_2"
	second.leaves_s = float(second.leaves_s) + 0.5
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"ctx": _game.ctx, "root": _game.ctx.root, "no_visuals": false, "cruise": 14.0})
	pieces.finish_build()
	pieces.set_process(false)
	var falls: Node3D = _planted("--plant-share", "	var free := RAIL_DUST_MOST - int(_ctx.pieces.live_dust_clouds())", "	var free := 99").new()
	root.add_child(falls)
	var player := StubPlayer.new()
	falls.build([_rows.rail, second], {"height": Callable(_game.ctx.terrain, "height"), "pieces": pieces, "player": player,
		"gravity": _game.ctx.tuning.f("gravity"), "draw": false}, {})
	player.at = falls.rest_of("rail") + Vector3(0.0, 0.0, float(_rows.rail.roll_m) * 0.5)
	var most := 0
	var dusty := 0
	var rolling := 0
	for i in int(20.0 * tick):
		falls.step(1.0 / tick)
		pieces.step_fx(1.0 / tick)
		var live := pieces.live_dust_clouds()
		most = maxi(most, live)
		if falls.state_of("rail") == "falling" and falls.state_of("rail_2") == "falling":
			rolling += 1
			dusty += int(live >= half - 2)
	_t.check("two carts leave half of the clouds free", most <= half, "%d of %d taken" % [most, Destructibles.CAMP_DUST_POOL])
	_t.check("and trail dust nearly all the way", rolling > 0 and dusty > rolling * 0.8, "%d of %d ticks" % [dusty, rolling])
	falls.queue_free()
	pieces.teardown()
	pieces.queue_free()


class Dummy extends Node3D:
	var kind := "chaser"
	var half_height := 0.0
	var gone := false

	func is_dead() -> bool:
		return gone


# A blow kills, and the first one brings another machine to the same place.
class StubCombat extends Node:
	var blows := []
	var newcomer: Dummy = null

	func strike(enemy: Node3D, _kind: String, _force: float, _element: String, source: String) -> void:
		blows.append([enemy.name, source])
		enemy.gone = true
		if newcomer == null:
			newcomer = _stand(get_parent(), "Newcomer", enemy.global_position)

	static func _stand(under: Node, called: String, at: Vector3) -> Dummy:
		var out := Dummy.new()
		out.name = called
		under.add_child(out)
		out.global_position = at
		out.add_to_group("enemy")
		return out


func _check_two_carts() -> void:
	var second: Dictionary = _rows.rail.duplicate(true)
	second.id = "rail_2"
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"no_visuals": true})
	var combat := StubCombat.new()
	root.add_child(combat)
	var falls: Node3D = _planted("--plant-stale", "	combat.strike(enemy, \"debris\", force, \"\", source)\n	_living_changed()",
			"	combat.strike(enemy, \"debris\", force, \"\", source)").new()
	root.add_child(falls)
	falls.build([_rows.rail, second], {"height": Callable(_game.ctx.terrain, "height"), "pieces": pieces, "player": StubPlayer.new(),
		"gravity": _game.ctx.tuning.f("gravity"), "draw": false, "combat": combat}, {})
	# Where a cart throws its twentieth dust it is still under way.
	var first := StubCombat._stand(root, "First", _puffs(float(Engine.physics_ticks_per_second), 1.0, false)[20] + Vector3.DOWN * 2.0)
	var ticks := 20 * Engine.physics_ticks_per_second
	while combat.blows.is_empty() and ticks > 0:
		ticks -= 1
		falls.step(1.0 / Engine.physics_ticks_per_second)
	_t.eq("two carts in one step: the dead one is hit once, the newcomer by the second cart", combat.blows,
			[[&"First", "debris:fall_rail"], [&"Newcomer", "debris:fall_rail_2"]])
	for node: Node in [falls, pieces, combat, first, combat.newcomer]:
		if node != null:
			node.free()
