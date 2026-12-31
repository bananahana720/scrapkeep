extends SceneTree
# guards: src/boss/boss.gd _commit_charge
# guards: src/boss/brindle_works.gd pull_up
# The charge phase keeps its promise of an opening: a crash alone takes nothing, a ram while he is open takes a pip
# and a plate, and then he shuts, for a green window in which blows do nothing would be a lie. Dry ground round him for as long as he is open, time enough to reach him from the far
# bank, no next lane until he has shut, no run that stops a step from the wall, and none that ends
# with the hull inside the scenery. A crash has to be a charge: never a step from where he was parked.
# PLANT --plant-wet-wreck -> [no slag burns round him while he is open]
# PLANT --plant-early-lane -> [the next lane waits until he has shut]
# PLANT --plant-lost-pip -> [a crash takes nothing, and the first ram in each opening one pip and one plate]
# PLANT --plant-false-green -> [he is green only while a ram counts]
# PLANT --plant-second-pip -> [a second ram in the same opening takes nothing]
# PLANT --plant-mute-mark -> [the mark says ram him from the crash until the ram]
# PLANT --plant-short-opening -> [a rolling ball reaches him from the far bank while he is open]
# PLANT --plant-shy-stop -> [a run ends in the wall or well short of it]
# PLANT --plant-free-pip -> [every crash has a proper run-up]
# PLANT --plant-soft-boom -> [a boom under his bow breaks and stops nothing]
# PLANT --plant-blind-stop -> [no run ends inside a ramp, a kicker or a mast]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")
const T := preload("res://tests/support/t.gd")
const HZ := 90

var _t := T.new("brindle_opening_test")
var _game
var _boss
var _early := 0
var _lanes := 0
var _shut_for := INF
var _what := {}


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	await physics_frame
	_stops()
	_game.events.boss_attack_telegraphed.connect(_on_warned)
	_crashes()
	_booms()
	_game.free()
	quit(_t.verdict())


func _on_warned(id, _warn) -> void:
	if String(id).begins_with("charge"):
		_lanes += 1
		if _shut_for < Rules.SHUT_BEAT - 0.02:
			_early += 1


func _crashes() -> void:
	_boss.jump_to_phase(3)
	var dt := 1.0 / HZ
	var throat: Node = _boss.ship.get_node("FurnaceThroat")
	var plates: Array = throat.find_children("CrashPlate*", "MeshInstance3D", true, false)
	var embers: Array = throat.find_children("CrashEmber*", "MeshInstance3D", true, false)
	var angle := 0.6
	var way := 1.0
	var dodged: Object = null
	var was := false
	var crashes := 0
	var rams := 0
	var twice := 0
	var false_green := 0.0
	var green := 0.0
	var unmarked := 0
	var struck_at := INF
	var bad := []
	var wet := 0
	var live := 0
	var open_s := 0.0
	var shortest := INF
	for i in roundi(110.0 * HZ):
		if _boss.phase != 3 or _boss.state != _boss.FIGHT:
			break
		# The wall is what a dodge earns: the player turns the ball back once his lane stands still.
		for h in _boss.active_hazards():
			if h.attack_id == "charge" and not h.aiming() and h != dodged:
				dodged = h
				way = -way
		# He no longer runs while the wall burns, so the test lights it where he will crash.
		if _boss.charging() and not _boss.hazards.any(func(h): return is_instance_valid(h) and h is BankFlood):
			_light(_boss.charge_aim())
		_game.player.intent.move = Vector2.RIGHT * way
		angle += way * 15.0 / 52.0 * dt
		Harness.put_ball(_game, _boss.arena.point_at(angle, 52.0, 1.05))
		_game.player.state.velocity = _boss.arena.tangent(angle) * 15.0 * way
		_game.run.heal(1000.0)
		_boss.advance(dt)
		var open: bool = _boss.stunned() or _boss.staggered()
		_shut_for = 0.0 if open else _shut_for + dt
		if _boss.stunned():
			open_s += dt
			if not was:
				crashes += 1
				struck_at = INF
			# The first opening passes unused. In each other one the ball rams him, and half a second later once more.
			var due := crashes > 1 and open_s > 1.0 and struck_at == INF
			if due:
				struck_at = open_s
				rams += 1
				_ram()
				if _boss.phase != 3 or _boss.state != _boss.FIGHT:
					break
			elif struck_at < INF and open_s > struck_at + 0.5 and _boss.stunned() and open_s < struck_at + 0.55:
				var had: int = _boss.works.hits
				_ram()
				twice += 1 if _boss.works.hits != had or T.plant_active("--plant-second-pip") else 0
			if struck_at == INF:
				var asked: Array = [] if T.plant_active("--plant-mute-mark") else _boss.plate_targets()
				unmarked += 0 if asked.size() == 1 and asked[0].what == "ram" else 1
			if not was or due:
				var left: int = _boss.ship.hull.tally().get("left", -1)
				if T.plant_active("--plant-lost-pip"):
					left += 1
				for tween in get_processed_tweens():
					tween.custom_step(1.6)
				var on := plates.filter(func(p): return p.visible).size()
				var lit := embers.filter(func(p): return p.visible).size()
				if left != Works.QUOTAS[3] - rams or on != left or lit != rams:
					bad.append([crashes, rams, left, on, lit])
			for h in _boss.hazards:
				if not is_instance_valid(h) or not h is BankFlood or not h.is_live():
					continue
				live += 1
				if T.plant_active("--plant-wet-wreck"):
					h.part(Vector3.ZERO, 0.0)
				if _wet(h):
					wet += 1
		elif was:
			if T.plant_active("--plant-early-lane"):
				_on_warned("charge", 1.4)
			if struck_at == INF:
				shortest = minf(shortest, open_s)
			open_s = 0.0
		if _boss.exposed():
			green += dt
			false_green += dt if not _boss.stunned() or open_s > struck_at + Rules.OPEN_AFTER_RAM + 2.0 * dt or T.plant_active("--plant-false-green") else 0.0
		was = _boss.stunned()
	_t.check("a crash takes nothing, and the first ram in each opening one pip and one plate", crashes > rams and rams == Works.QUOTAS[3] and bad.is_empty(),
		"%d crashes, %d rams, wrong %s" % [crashes, rams, bad])
	_t.check("a second ram in the same opening takes nothing", twice == 0, "%d" % twice)
	_t.check("the mark says ram him from the crash until the ram", unmarked == 0, "%d steps without" % unmarked)
	_t.check("he is green only while a ram counts", green > 3.0 and false_green == 0.0, "%.2f of %.2f s green for nothing" % [false_green, green])
	_t.check("no slag burns round him while he is open", live > 0 and wet == 0, "%d of %d live steps wet" % [wet, live])
	_t.check("the next lane waits until he has shut", _lanes >= 4 and _early == 0, "%d of %d lanes early" % [_early, _lanes])
	# From the far bank he is 45 m off. The hull and the ball take 8 of them.
	var need := 37.0 / float(_game.tuning.f("cruise")) + 0.5
	if T.plant_active("--plant-short-opening"):
		shortest = 2.6
	_t.check("a rolling ball reaches him from the far bank while he is open", shortest >= need - 0.05 and shortest < INF,
		"open %.2f s, the roll takes %.2f s" % [shortest, need])


# As a ball at full speed strikes him, through the same door as every blow in the game.
func _ram() -> void:
	_boss.on_struck(_boss.ship.hull, "ram", "", {"punch": 400.0})


func _light(run: Dictionary) -> void:
	var mark = BankFlood.new()
	mark.ground = _boss.arena.ground
	Works.heat_bank(mark, _boss.arena, run.from + run.heading * 55.0, Vector3.ZERO)
	_boss.arena.add_child(mark)
	_boss.hazards.append(mark)
	mark.step(mark.warn_seconds + 0.01)


func _wet(h) -> bool:
	for k in 24:
		for r in [5.0, 9.0, 13.5]:
			var p: Vector3 = _boss.ship.global_position + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 24.0) * r
			p.y = _boss.arena.ground(p) + 1.0
			if h.contains(p):
				return true
	return false


func _stops() -> void:
	var arena = _boss.arena
	var half := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var runs := 0
	var inside := []
	var moved := 0.0
	var shy := 0
	var into := 0
	var shortest := INF
	for r in [0.0, 12.0, 30.0, 49.0]:
		for a in range(0, 360, 24):
			for b in range(0, 360, 15):
				for to in [15.0, 33.0, 50.0]:
					var from: Vector3 = arena.point_at(deg_to_rad(a), r)
					var way: Vector3 = (arena.point_at(deg_to_rad(b), to) - from).slide(Vector3.UP)
					if way.length() < 6.0:
						continue
					var wall: float = Works.travel_to_rim(arena, from, way.normalized())
					var length := way.length() + 10.0
					var heading := way.normalized()
					if wall < 4.0:
						continue
					if T.plant_active("--plant-blind-stop"):
						length = minf(length, wall)
					else:
						var asked := length
						var run := Works.wall_run(arena, from, heading, from + way, half)
						if run.is_empty():
							run = Works.short_run(arena, from, heading, length, half, 4.0)
						heading = run.heading
						length = run.length
						if not run.into_wall:
							moved = maxf(moved, absf(length - minf(asked, wall)))
							if T.plant_active("--plant-shy-stop"):
								length = Works.travel_to_rim(arena, from, heading) - 1.0
							if Works.travel_to_rim(arena, from, heading) - length <= Works.WALL_NEAR:
								shy += 1
						else:
							into += 1
							shortest = minf(shortest, wall if T.plant_active("--plant-free-pip") else length)
					runs += 1
					if _overlaps(space, from + heading * length, heading):
						inside.append([r, a, b, to])
	_t.check("no run ends inside a ramp, a kicker or a mast", inside.is_empty(),
		"%d of %d runs, stop moved up to %.0f m, first %s %s" % [inside.size(), runs, moved, inside.slice(0, 4), _what.keys()])
	_t.check("a run ends in the wall or well short of it", shy == 0 and into > 0, "%d stop short, %d of %d crash" % [shy, into, runs])
	_t.check("every crash has a proper run-up", into > 0 and shortest >= Works.RUN_UP, "shortest %.1f m, at least %.0f m" % [shortest, Works.RUN_UP])


# His own fallen crane booms, laid out by the crane phase's end.
func _booms() -> void:
	var works = _boss.works
	for bundle in works.loads:
		bundle.stolen = 1
	works.drop_booms(_boss.ship)
	var half := Requisition.HULL.z * 0.5
	var width := Requisition.HULL.x * 0.5
	var boom: Node3D = works.get_child(works.get_child_count() - 1)
	var foot := boom.to_global(Vector3.ZERO)
	var way := -boom.global_basis.z.slide(Vector3.UP).normalized()
	var before: int = works.hits
	if not T.plant_active("--plant-soft-boom"):
		works.plough(foot - way * (half - 1.0), way, half, width)
	_t.check("a boom under his bow breaks and stops nothing", not boom.visible and works.hits == before,
		"still up %s, %d pips taken" % [boom.visible, works.hits - before])


func _overlaps(space: PhysicsDirectSpaceState3D, at: Vector3, heading: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Requisition.HULL.x * 0.9, 2.0, Requisition.HULL.z * 0.9)
	query.shape = box
	at.y = _boss.arena.ground(at) + 1.6
	query.transform = Transform3D(Basis.looking_at(heading), at)
	query.collision_mask = 1
	for hit in space.intersect_shape(query, 32):
		if not hit.collider is StaticBody3D:
			continue
		var owner = hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
		if owner is CollisionShape3D and not owner.shape is ConcavePolygonShape3D:
			_what[str(owner.shape.get_class(), " ", owner.position.snapped(Vector3.ONE), " ", hit.collider.name)] = 1
			return true
	return false
