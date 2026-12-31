extends SceneTree
# guards: src/combat/combat.gd _part_punch punch_of _on_slam_crack

# "+N punch" on a part makes the ball itself hit harder: rams and slams, at any weight. It does not touch shots.

const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const SPEED := 22.0

var _t := T.new("part_punch_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.flow.launch_from_title(ClassDef.by_id("pylon_engineer"))
	for tick in 6:
		await physics_frame
	var combat = game.combat
	for weight in [1.0, 10.0]:
		combat.heft_override = weight
		_fit(game, [])
		var bare: float = combat.punch_of("ram", SPEED)
		var slam: float = combat.punch_of("slam", SPEED)
		var bolt: float = combat.punch_of("arc", SPEED)
		_t.near("a ram without parts at weight %d" % weight, bare, (14.0 + SPEED * 1.3) * weight, 0.01)
		_fit(game, ["rime_rounds"])
		_t.near("6 punch in a ram at weight %d" % weight, combat.punch_of("ram", SPEED) - bare, 6.0 * weight, 0.01)
		_t.near("6 punch in a slam at weight %d" % weight, combat.punch_of("slam", SPEED) - slam, 6.0 * weight, 0.01)
		_t.near("a shot stays as it was at weight %d" % weight, combat.punch_of("arc", SPEED), bolt, 0.001)
		_fit(game, ["rime_rounds", "rime_rounds"])
		_t.near("two parts add up at weight %d" % weight, combat.punch_of("ram", SPEED) - bare, 12.0 * weight, 0.01)
	_fit(game, ["rime_rounds"])
	combat.heft_override = 3.0
	# A special names the blow it wants; the part's punch must not blow that up.
	var kit = combat.get_node("RivetKit")
	_t.near("a special's slam of 200 stays 200", combat.punch_of("slam", kit.slam_force(200.0)), 200.0, 0.01)
	_t.near("a special's ram of 200 stays 200", combat.punch_of("ram", kit.ram_force(200.0)), 200.0, 0.01)
	_fit(game, [])
	for weight in [1.0, 10.0]:
		combat.heft_override = weight
		_rivet(game, 0)
		var plain := _rammed(game)
		var special := _rammed(game, "special")
		_rivet(game, 10)
		_t.near("ten rivet panels add ten to a ram at weight %d" % weight, _rammed(game) - plain, 10.0, 0.01)
		_t.near("and nothing to a special's ram at weight %d" % weight, _rammed(game, "special"), special, 0.01)
	_rivet(game, 0)
	_fit(game, ["rime_rounds"])
	combat.heft_override = 1.0
	_t.near("a machine that is rammed loses the whole blow", _rammed(game), 14.0 + 6.0 + SPEED * 1.3, 0.01)
	game.free()
	await process_frame
	quit(_t.verdict())


func _fit(game, parts: Array) -> void:
	game.run.parts.clear()
	for id in parts:
		game.run.add_part(id, "test")
	game.build.recompute()


func _rivet(game, count: int) -> void:
	game.run.panels.clear()
	for i in count:
		game.run.panels.append("punch_rivet")
	game.build.recompute()


func _rammed(game, source := "") -> float:
	var foe = game.combat.spawn_enemy("chaser", game.player.shown_position() + Vector3(0.0, 0.0, 9.0))
	foe.plating = 0.0
	foe.max_hp = 100000.0
	foe.hp = foe.max_hp
	foe.set_physics_process(false)
	game.combat.strike(foe, "ram", SPEED, "", source)
	var lost: float = foe.max_hp - foe.hp
	foe.free()
	return lost
