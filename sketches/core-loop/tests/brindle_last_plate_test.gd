extends SceneTree
# guards: src/boss/boss.gd _runs_twice _come_back bow_set, src/boss/brindle_works.gd tally telling
# On his last plate he comes straight back out of the first crash, and two horns say so before the run. Only the second
# crash in a row opens him. A ram on his bow stops him once, then only the wall helps. Every round says at its start
# what it asks for, and in the last one the bar shows what is left.
# PLANT --plant-opens-at-once -> [90 Hz on his last plate the first crash opens nothing and the second does]
# PLANT --plant-one-horn -> [90 Hz two horns before the first run, one before the second]
# PLANT --plant-soft-bow -> [a second ram on his bow does not stop him]
# PLANT --plant-bow-stays -> [the wall takes the set bow off him]
# PLANT --plant-empty-bar -> [the bar stands whole through the chase, then cracked]
# PLANT --plant-no-words -> [every round begins with its words]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Boss := preload("res://src/boss/boss.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Objectives := preload("res://src/core/objectives.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Arena := preload("res://src/boss/arena.gd")
const RunState := preload("res://src/core/run_state.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const Perch := preload("res://src/presentation/brindle_perch.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_last_plate_test")
var _game: Game
var _boss: Boss
var _eye: Camera3D


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_eye = Camera3D.new()
	root.add_child(_eye)
	_eye.far = 400.0
	for hz: int in [60, 90, 120]:
		_enter()
		var first := _runs(hz, 1)
		var _a := _t.eq("%d Hz before that every crash opens him, called by one horn" % hz, first, [[true, 1]])
		_enter()
		_boss.works.hits = 2
		if hz == 90 and T.plant_active("--plant-opens-at-once"):
			_boss.came_back = true
		var runs := _runs(hz, 4)
		var _b := _t.eq("%d Hz on his last plate the first crash opens nothing and the second does" % hz,
			runs.map(func(r: Array) -> bool: return r[0]), [false, true, false, true])
		var horns := runs.map(func(r: Array) -> int: return r[1])
		var _c := _t.eq("%d Hz two horns before the first run, one before the second" % hz, horns, [2, 1, 2, 1])
	_bow()
	_order()
	_bar()
	_words()
	_game.free()
	quit(_t.verdict())


func _enter() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	_boss.jump_to_phase(3)


func _lane() -> Hazard:
	for one: Variant in _boss.hazards:
		if not is_instance_valid(one):
			continue
		var h: Hazard = one
		if h.attack_id == "charge" and not h.is_done():
			return h
	return null


# The ball circles and turns back the moment each lane stands still. One row for each crash: did it open him, and how
# many horns came before it.
func _runs(hz: int, wanted: int) -> Array:
	var rows := []
	var dt := 1.0 / hz
	var arena: Arena = _boss.arena
	var run: RunState = _game.run
	var radius := 36.0
	var speed := 14.0
	var angle := 0.7
	var way := 1.0
	var turned: Hazard = null
	var row := {}
	for i in 120 * hz:
		if rows.size() >= wanted or not _boss.active() or _boss.phase != 3:
			break
		_game.player.intent.move = Vector2.RIGHT * way
		angle += way * speed / radius * dt
		Harness.put_ball(_game, arena.point_at(angle, radius, Tuning.RADIUS))
		_game.player.state.velocity = Arena.tangent(angle) * speed * way
		PackPressure.observe_tick(_game.player.state.velocity, dt)
		run.advance(dt)
		run.heal(1000.0)
		_eye.make_current()
		_eye.look_at_from_position(_boss.arena.global_position + Vector3.UP * 80.0, _boss.ship.global_position, Vector3.FORWARD)
		var lane := _lane()
		if lane != null and not lane.aiming() and turned != lane:
			turned = lane
			way = -way
		var horns: int = _boss.works.horns
		_boss.advance(dt)
		if T.plant_active("--plant-one-horn"):
			_boss.works.hush_horn()
		if _boss.charge_coming() and row.is_empty():
			row = {"horns": horns, "opened": _boss.stuns}
		elif not row.is_empty() and not _boss.charge_coming():
			var away: Vector3 = _boss.ship.global_position - arena.global_position
			var out := away.slide(Vector3.UP).length()
			if out >= Rules.CHARGE_STOP_R - 0.5:
				rows.append([_boss.stuns > int(row["opened"]), _boss.works.horns - int(row["horns"])])
			row = {}
	return rows


func _charging() -> void:
	var run: RunState = _game.run
	var hz := Engine.physics_ticks_per_second
	for i in 40 * hz:
		if _boss.charging():
			return
		run.heal(1000.0)
		_boss.advance(1.0 / hz)


func _bow() -> void:
	_enter()
	var arena: Arena = _boss.arena
	Harness.put_ball(_game, arena.point_at(0.3, 30.0, 1.0))
	var stopped := []
	for i in 2:
		_boss.ready_charge(Boss.CHARGE_REST, 0.0)
		_charging()
		if i == 1 and T.plant_active("--plant-soft-bow"):
			_boss.bow_set = false
		var before := _boss.clashes
		var plating := _boss.plating_for(_boss.ship.hull, "ram", "")
		_boss.on_struck(_boss.ship.hull, "ram", "", {"punch": 400.0, "plating": plating, "gain": 0.0})
		stopped.append(_boss.clashes > before)
	var _a := _t.eq("a second ram on his bow does not stop him", stopped, [true, false])
	_enter()
	_boss.bow_set = true
	var crash := _runs(90, 1)
	if T.plant_active("--plant-bow-stays"):
		_boss.bow_set = true
	_boss.ready_charge(Boss.CHARGE_REST, 0.0)
	_charging()
	var _b := _t.eq("the wall takes the set bow off him", [crash.size(), _boss.plating_for(_boss.ship.hull, "ram", "")], [1, Rules.CLASH_PUNCH])
	# On his last plate no ram stops him at all.
	_boss.works.hits = 2
	var _c := _t.eq("on his last plate no ram stops him", _boss.plating_for(_boss.ship.hull, "ram", ""), Rules.BOW_SET)


func _order() -> void:
	_enter()
	var said := [_said()]
	_boss.works.hits = 2
	said.append(_said())
	_boss.came_back = true
	said.append(_said())
	var _a := _t.eq("his last plate has an order of its own until he came back once", said, ["bait_charge", "bait_twice", "bait_charge"])


func _said() -> String:
	return Objectives.choose({"state": "boss"}.merged(_boss.plate_reading(), true))


func _bar() -> void:
	_enter()
	_boss.works.loads[0].stolen = 10
	_boss.jump_to_phase(Boss.CHASE_PHASE)
	if T.plant_active("--plant-empty-bar"):
		_boss.state = Boss.DEFEATED
	var plate := BossPlate.new()
	var flow: Object = _game.flow
	plate.leaves = flow.call("bar_rule")
	plate.bind(_boss.ship.hull)
	var shown := [_left_on(plate)]
	var _off: bool = _boss.works.shed_case(_boss.scooter.global_position)
	shown.append(_left_on(plate))
	var _a := _t.eq("the bar stands whole through the chase, then cracked", shown, ["whole", "cracked"])
	var _b := _t.check("and nothing points at the wreck it ran from", plate.body() == null)
	plate.unbind()
	plate.free()


# What is drawn of his last piece after five seconds in the chase: the same two numbers the plate draws itself from.
func _left_on(plate: BossPlate) -> String:
	for i in 50:
		plate.watch(true, 0.1)
	if not (plate.active() and plate.in_mind()):
		return "no bar"
	if plate.health() <= 0.0:
		return "empty"
	return "cracked" if plate.wear() > 0.0 else "whole"


func _words() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	var stuck := []
	var lines := {}
	for phase: int in [1, 2, 3]:
		_boss.jump_to_phase(phase)
		if T.plant_active("--plant-no-words"):
			_boss.works.wait_anew()
		stuck.append(_boss.plate_reading()["stuck"])
		lines[_boss.plate_reading()["line"]] = true
	for i in 2:
		_boss.works.score(3, Vector3.ZERO)
	stuck.append(_boss.plate_reading()["stuck"])
	lines[_boss.plate_reading()["line"]] = true
	# He points once a round, and the words for the last plate come with it.
	var arena: Node = _boss.arena
	var river: Node = arena.get_node("RiverIntake")
	var chair: Perch = river.get("chair")
	var ball: Node = _boss.ctx.player
	var from: Vector3 = ball.call("shown_position")
	var _hit := _boss.works.hit_admiral(from, chair.middle(), from, _boss.ship.hull)
	var _d := _t.check("a shot at the admiral brings the words of the last plate back", not lines.has(_boss.plate_reading()["line"]))
	_boss.jump_to_phase(Boss.CHASE_PHASE)
	stuck.append(_boss.plate_reading()["stuck"])
	lines[_boss.plate_reading()["line"]] = true
	var _a := _t.eq("every round begins with its words", stuck, [true, true, true, true, true])
	var _b := _t.eq("and each is a line of its own", lines.size(), 5)
	_boss.works.no_gain(60.0)
	var _c := _t.check("a player who then gains nothing for long reads it again", not lines.has(_boss.plate_reading()["line"]))
