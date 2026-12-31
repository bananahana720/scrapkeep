# smoke: fixed-fps=90
extends SceneTree
# guards: src/combat/enemy.gd _floor_is_height on_firm_ground
# guards: src/world/terrain.gd firm_square _is_firm
# guards: src/combat/ground.gd firm_square
# guards: src/combat/horde_soa.gd _step_current_roster _step_native

# The crowd's shared step (horde_soa.gd) knows the ground by its height alone, and walks straight at the ball without a
# look for an edge. In a park over open sky a machine takes it only on firm ground, away from every edge, and is asked
# again when it comes into another square. Here: who takes it, that no firm square has sky close by, and that a crowd
# which walks at a ball across gaps in the deck, on the native and on the GDScript stepper, goes over no side from it.
# Open (also without the shared step): a machine on its own step takes a deck's cliff side, lower than the deck but over
# the sky line, for carried ground (_short_of_sky), slides down it and is rung out. So "nobody is lost" is a known failure.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
# Where the ball lies: a deck with open sky between it and much of the ground round it.
const STAND := Vector2(-24.0, 12.0)
const SQUARE := Enemy.FIRM_SQUARE_M
const AROUND := 4.0
const SQUARES_ASKED := 1000
const CROWD := 40
const WALK_S := 4.5

var _t := T.new("crowd_over_sky_test")
var _game: Game
var _ball := Vector3.ZERO
var _sky := 0.0


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration", "integer_division")
func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


func _clear() -> void:
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.free()


func _height(at: Vector2) -> float:
	return _game.ctx.terrain.height(at.x, at.y)


func _firm(at: Vector2) -> bool:
	return _game.combat.ground.firm_square(floori(at.x / SQUARE), floori(at.y / SQUARE), SQUARE, _sky)


func _enter(stage: int) -> void:
	_clear()
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	_game.world.director.paused = true
	_sky = _game.ctx.terrain.map().sky_below()
	_ball = _game.player.ball_position()
	await _frames(30)
	_clear()


func _run() -> void:
	seed(20261231)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass

	var sky_stages := []
	for i in _game.ctx.terrain.maps.size():
		if _game.ctx.terrain.maps[i].sky_below() > -INF:
			sky_stages.append(i + 1)
	_t.check("there are parks over open sky", sky_stages.has(STAGE), str(sky_stages))
	# The crowd's own stage last, so that it is entered once.
	sky_stages.erase(STAGE)
	sky_stages.append(STAGE)
	for stage: int in sky_stages:
		await _enter(stage)
		_no_sky_near_a_firm_square(stage)
	var places := _find_crowd()
	_t.check("there is room for a crowd with gaps between it and the ball", places.size() >= CROWD, "%d places" % places.size())
	if places.size() >= CROWD:
		await _who_takes_the_shared_step(places)
		for native: bool in [true, false]:
			await _a_crowd_walks(places, native)
	_clear()
	_game.free()
	quit(_t.verdict())


# Every metre of a firm square and of AROUND metres round it is deck, without a hole or a tube.
func _no_sky_near_a_firm_square(stage: int) -> void:
	var terrain = _game.ctx.terrain
	var half := int(terrain.PARK_HALF / SQUARE)
	var firm: Array[Vector2i] = []
	for cz in range(-half, half):
		for cx in range(-half, half):
			if _game.combat.ground.firm_square(cx, cz, SQUARE, _sky):
				firm.append(Vector2i(cx, cz))
	_t.check("stage %d has firm ground" % stage, firm.size() > 100, "%d squares" % firm.size())
	var stride := ceili(float(firm.size()) / SQUARES_ASKED)
	var span := int(SQUARE + 2.0 * AROUND)
	var asked := 0
	var bad := 0
	var first := ""
	for k in range(0, firm.size(), stride):
		var corner := Vector2(firm[k]) * SQUARE - Vector2(AROUND, AROUND)
		asked += 1
		for dz in span + 1:
			for dx in span + 1:
				var x := corner.x + dx
				var z := corner.y + dz
				var h: float = terrain.height(x, z)
				if h < _sky or not is_nan(terrain.hole_floor_at(x, z)) or terrain.in_tube(Vector3(x, h + 0.5, z)):
					bad += 1
					if first == "":
						first = "square %s at (%.0f, %.0f) height %.1f, sky %.1f" % [firm[k], x, z, h, _sky]
	_t.check("stage %d: no sky, hole or tube within %d m of a firm square" % [stage, int(AROUND)], asked > 0 and bad == 0,
		"%d squares asked, %d bad points %s" % [asked, bad, first])


# The first point on the way from `from` to `to` that is sky, as metres from `from`, or INF.
func _gap_at(from: Vector2, to: Vector2) -> float:
	var far := from.distance_to(to)
	var way := from.direction_to(to)
	for step in range(1, int(far)):
		if _height(from + way * step) < _sky:
			return float(step)
	return INF


# Firm places far from the ball from which the straight way to it leaves the deck soon. Sets the ball down.
func _find_crowd() -> Array[Vector2]:
	_ball = _game.ctx.terrain.drop_point(STAND.x, STAND.y, 1.05)
	var found: Array[Vector2] = []
	for z in range(-30, 31):
		for x in range(-30, 31):
			var at := STAND + Vector2(x, z) * 4.0
			var far := at.distance_to(STAND)
			if far >= 60.0 and far <= 120.0 and _height(at) >= _sky and _firm(at) and _gap_at(at, STAND) <= 30.0:
				found.append(at)
	return found


func _chaser(at: Vector2) -> Enemy:
	var enemy: Enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.y, 1.0))
	enemy.hp = 1000000.0
	enemy.global_position = _game.ctx.terrain.drop_point(at.x, at.y, enemy.half_height)
	return enemy


func _spread(places: Array[Vector2], count: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in count:
		out.append(places[k * places.size() / count])
	return out


# Deck with open sky a few metres off, as far from the ball as the crowd.
func _find_edges(count: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var here := Vector2(_ball.x, _ball.z)
	for z in range(-40, 41):
		for x in range(-40, 41):
			var at := here + Vector2(x, z) * 3.0
			var far := at.distance_to(here)
			if far < 60.0 or far > 120.0 or _height(at) < _sky + 1.0:
				continue
			var inside := true
			var sky_near := false
			for turn in 8:
				var way := Vector2.from_angle(TAU * turn / 8.0)
				inside = inside and _height(at + way * 1.5) >= _sky
				sky_near = sky_near or _height(at + way * 4.0) < _sky
			if inside and sky_near and out.all(func(p: Vector2) -> bool: return p.distance_to(at) > 5.0):
				out.append(at)
	return _spread(out, mini(count, out.size()))


func _who_takes_the_shared_step(places: Array[Vector2]) -> void:
	_clear()
	var inland: Array[Enemy] = []
	inland.assign(_spread(places, CROWD).map(_chaser))
	var rim: Array[Enemy] = []
	rim.assign(_find_edges(12).map(_chaser))
	for enemy: Enemy in inland + rim:
		enemy.run_speed = 0.0
	await _frames(30)
	var outer_firm := 0
	var firm_shared := 0
	var outer_rim := 0
	var rim_firm := 0
	var rim_shared := 0
	for enemy: Enemy in inland:
		if enemy.lod_tier != Enemy.LodTier.NEAR and enemy.on_firm_ground():
			outer_firm += 1
			if enemy.soa_pack_flags(_game.player, Callable(), true) & Enemy.SOA_FLAG_CAN_FAST:
				firm_shared += 1
	for enemy: Enemy in rim:
		if enemy.lod_tier != Enemy.LodTier.NEAR:
			outer_rim += 1
			if enemy.on_firm_ground():
				rim_firm += 1
			if enemy.soa_pack_flags(_game.player, Callable(), true) & Enemy.SOA_FLAG_CAN_FAST:
				rim_shared += 1
	_t.check("far machines on firm ground take the shared step", outer_firm >= 20 and firm_shared == outer_firm,
		"%d of %d" % [firm_shared, outer_firm])
	_t.check("far machines by a deck edge are not on firm ground", outer_rim >= 6 and rim_firm == 0, "%d of %d firm" % [rim_firm, outer_rim])
	_t.check("far machines by a deck edge take their own steps", outer_rim >= 6 and rim_shared == 0, "%d of %d shared" % [rim_shared, outer_rim])
	_clear()
	await _frames(5)


func _a_crowd_walks(places: Array[Vector2], native: bool) -> void:
	var name := "native" if native else "GDScript"
	_clear()
	await _frames(5)
	var soa: HordeSoA = _game.combat.crowd_table()
	soa.native_disabled = not native
	var rung := []
	var note := func(kind: String, at: Vector3): rung.append([kind, at])
	_game.events.enemy_ringed_out.connect(note)
	var crowd: Array = _spread(places, CROWD).map(_chaser)
	var from: Array = crowd.map(func(e: Enemy) -> Vector3: return e.global_position)
	var shared := {}
	var left := {}
	var stale := {}
	var lowest := INF
	# By machine: whether it was in the shared step when it last stood on a deck.
	var from_shared := {}
	var over := {}
	var stepper_right := 0
	var ticks := int(WALK_S * Engine.physics_ticks_per_second)
	for tick in ticks:
		await _frames(1)
		if soa.count > 0 and soa.is_native_active() == native:
			stepper_right += 1
		for i in soa.count:
			var enemy: Enemy = soa.nodes[i]
			if not is_instance_valid(enemy) or soa.tier[i] == Enemy.LodTier.NEAR:
				continue
			var id: int = enemy.get_instance_id()
			if soa.flags[i] & Enemy.SOA_FLAG_CAN_FAST:
				shared[id] = true
				if not enemy.on_firm_ground():
					stale[id] = enemy.global_position
			elif shared.has(id) and not enemy.on_firm_ground():
				left[id] = true
		for k in crowd.size():
			var enemy = crowd[k]
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			var at: Vector3 = enemy.global_position
			lowest = minf(lowest, at.y)
			var i: int = soa.nodes.find(enemy)
			if absf(at.y - enemy.half_height - _height(Vector2(at.x, at.z))) < 0.3:
				from_shared[k] = i >= 0 and soa.tier[i] != Enemy.LodTier.NEAR and soa.flags[i] & Enemy.SOA_FLAG_CAN_FAST != 0
			elif at.y < _sky and from_shared.get(k, false):
				over[k] = at
	var alive := 0
	var walked := 0.0
	for k in crowd.size():
		if is_instance_valid(crowd[k]) and not crowd[k].is_dead():
			alive += 1
			walked += crowd[k].global_position.distance_to(from[k]) / CROWD
	_t.check("%s: that stepper did the walking" % name, stepper_right > ticks * 9 / 10, "%d of %d ticks" % [stepper_right, ticks])
	_t.check("%s: the crowd walked, and machines went from firm ground to the edges" % name,
		walked > 8.0 and shared.size() >= 20 and left.size() >= 10,
		"%.1f m on average, %d took the shared step, %d left it" % [walked, shared.size(), left.size()])
	_t.check("%s: none keeps the shared step off firm ground" % name, stale.is_empty(), "%d, at %s" % [stale.size(), stale.values().slice(0, 3)])
	_t.check("%s: none goes over the side from the shared step" % name, over.is_empty(), "%d, at %s" % [over.size(), over.values().slice(0, 3)])
	_t.known_failure("%s: none ever goes below the sky line" % name, lowest >= _sky, "lowest %.1f, sky %.1f" % [lowest, _sky])
	_t.known_failure("%s: none is lost" % name, alive == CROWD and rung.is_empty(), "%d of %d, rung out %s" % [alive, CROWD, rung.slice(0, 3)])
	_game.events.enemy_ringed_out.disconnect(note)
	soa.native_disabled = false
	_clear()
