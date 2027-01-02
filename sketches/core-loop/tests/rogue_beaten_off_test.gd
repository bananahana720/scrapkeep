# smoke: timeout=240s
extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The roaming rogue of the first park says that it may be left standing and what it pays. Beaten off, it says that it gave
# up, leaves its scrap on the ground where the player can roll to it, clanks once and its music ends. After Continue it
# does not come back to pay again. When the Warden is next its plate goes. The timbers further down each carry a board.
# Evidence limit: the plate is read through its accessors, and what the board shows is not judged.

const STAGE := 1
const BESIDE_M := 22.0
const LANDS_S := 3.0
const GONE_S := 20.0

var _t := T.new("rogue_beaten_off_test")
var _c
var _facts: Array[String] = []
var _left := 0


func _initialize() -> void:
	_c = Continued.new(self, "rogue_beaten_off_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(STAGE)
	_c.game.ctx.calm = true
	_boards()
	var rogue: Node3D = await _met()
	if _t.check("the rogue is met", rogue != null):
		var plate := BossPlate.new()
		root.add_child(plate)
		plate.bind(rogue)
		_t.eq("its plate says that it may be left", plate.rogue_says(), BossPlate.ROGUE_SAYS)
		_t.check("and what it pays", plate.pays() > 0, str(plate.pays()))
		_t.near("its bar is full", plate.bar_fraction(), 1.0)
		await _beaten(rogue, plate)
		plate.free()
		_t.check("Continue goes on", await _c.again())
		await _c.built()
		_t.check("and it does not come back to pay again", _c.game.world.rogue_plan.is_empty())
	_c.game.flow.retry_stage()
	await _c.built()
	_c.game.ctx.calm = true
	rogue = await _met()
	if _t.check("a new try meets it", rogue != null):
		var plate := BossPlate.new()
		root.add_child(plate)
		plate.bind(rogue)
		rogue.go_home()
		_t.check("sent home, because the Warden is next, it has no plate", not plate.active())
		_c.game.run.extra[RunFacts.KEY] = {"rival_1": "spared", "rival_spared": true}
		Signal(rogue, "died").emit(rogue.global_position, 0)
		var _over: bool = _t.check("let go before and beaten now, it is beaten", RunFacts.value(_c.game.run, "rival_1", "") == "finished" and RunFacts.value(_c.game.run, "rival_spared", true) == false)
		_c.game.run.extra[RunFacts.KEY] = {}
		rogue.call("gone")
		var _met_again: bool = _t.check("and it was not let go, it is met again", RunFacts.value(_c.game.run, "rival_spared", false) == false)
		plate.free()
	_c.close()
	quit(_t.verdict())


func _beaten(rogue: Node3D, plate: BossPlate) -> void:
	_c.game.events.world_fact.connect(func(fact: String, _at: Vector3) -> void: _facts.append(fact))
	var _linked := Signal(_c.game.events, "moment_seen").connect(func(moment: String, _by: Dictionary) -> void: _left += int(moment == "rogue_left"))
	var field = _c.game.ctx.build.scrap
	var lay: int = field.count()
	var had: int = _c.game.run.scrap
	var pays := plate.pays()
	# The ball waits aside, so that nothing is rolled over yet.
	rogue.take_damage(rogue.max_hp)
	_t.check("it leaves at half its health", rogue.leaving and rogue.hp > 0.0)
	_t.eq("its plate says that it gave up", plate.rogue_says(), BossPlate.GAVE_UP)
	_t.near("and its bar is empty", plate.bar_fraction(), 0.0)
	_t.eq("it is told once, for the clank", _facts.count("rogue_beaten_off"), 1)
	await _c.ticks(roundi(LANDS_S * Engine.physics_ticks_per_second))
	var got: int = field.count() - lay + _c.game.run.scrap - had
	_t.check("its scrap lies on the ground", got >= pays, "%d pieces of %d" % [got, pays])
	for i in roundi(GONE_S * Engine.physics_ticks_per_second):
		if not is_instance_valid(rogue):
			break
		await physics_frame
	var _let_go: bool = _t.check("once it is gone, it was let go", RunFacts.value(_c.game.run, "rival_1", "") == "spared")
	var _told: bool = _t.check("and its leaving was told once", _left == 1, str(_left))
	_c.game.flow.keep_now()


func _boards() -> void:
	var walls: Array[Node] = _c.game.world.find_children("Stoplogs_*", "Node3D", true, false)
	_t.check("the park has a wall of timbers", not walls.is_empty())
	for wall: Stoplogs in walls:
		var boards := wall.find_children("HitHere*", "Node3D", false, false)
		if boards.is_empty():
			print("no boards: this run draws nothing")
			continue
		_t.eq("every opening has its board", boards.size(), wall.bays)


func _met() -> Node3D:
	var plan: Dictionary = _c.game.world.rogue_plan
	if plan.is_empty():
		return null
	_c.game.player.reset_to(_c.game.ctx.terrain.drop_point(plan.at.x + BESIDE_M, plan.at.y, Tuning.RADIUS + 0.05))
	_c.game.ctx.calm = false
	for i in 60:
		await _c.ticks(1)
		if is_instance_valid(_c.game.world.rogue):
			break
	_c.game.ctx.calm = true
	return _c.game.world.rogue
