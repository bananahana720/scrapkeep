extends SceneTree

# guards: src/combat/line_cutter.gd _landing _dodge
# guards: src/combat/attack_budget.gd _kind_has_room
# PLANT --plant-aims-here -> [a ball that rolls on as it did is hit], [the mark lies where the ball rolls to]
# PLANT --plant-all-throw -> [no more than two cutters' marks lie at once]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

# How long a throw at a ball on the ground may take, from the machine's arrival to its landing.
const LONGEST_S := 10.0
const ROLLS_MPS := 5.0
# Four cutters get this long for a throw each.
const ROUND_S := 12.0

var game
var t := T.new("enemy_line_cutter_test")
var ball := Vector3.ZERO
var facts := []


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)
	game.player.set_frozen(true)


func _spawn():
	var at := Vector3(ball.x + 9.0, 0.0, ball.z + 3.0)
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.5
	var unit = game.combat.spawn_enemy("line_cutter", at)
	unit.hp = 100000.0
	unit._rest = 0.1
	facts.clear()
	unit.attack_phase.connect(func(fact: Dictionary): facts.append(fact))
	return unit


@warning_ignore("untyped_declaration")
func _begin(unit) -> void:
	unit._rest = 99.0
	unit.next_attack = "line"
	unit.phase = unit.Phase.ROAM
	unit._warn(unit._flat_to_ball())


# Drive one throw by hand: commit, hold the ball in the ring, set the line state, and step until
# the unit is back to roaming. The line flags are set again each frame so the frozen player's tick
# cannot clear them before the landing.
func _throw(unit, hooked: bool, gliding: bool, interrupt := false, height := 0.0) -> void:
	_begin(unit)
	if interrupt:
		await physics_frame
		unit.knock(Vector3.RIGHT, 20.0)
	for frame in 300:
		game.player.reset_to(ball + Vector3.UP * height)
		game.player.set_velocity_now(Vector3.ZERO)
		game.player.kit.hooked = hooked
		game.player.kit.gliding = gliding
		await physics_frame
		if unit.phase == unit.Phase.ROAM:
			break


func _run() -> void:
	await _boot()
	var unit = _spawn()
	unit.set_physics_process(false)
	unit.set_physics_process(true)
	var kit = game.player.kit
	game.player.set_frozen(true)
	kit.hooked = true
	var stuck := false
	await physics_frame
	stuck = kit.hooked
	t.check("line fake without a drive", stuck, "kit.hooked stays true across a frozen tick: %s" % stuck)
	_begin(unit)
	var open: Dictionary = facts[0] if not facts.is_empty() else {}
	var tele = unit.telegraph()
	t.check("E22 windup PROJECTILE", open.get("row", "") == "E22" and open.get("phase", "") == "windup" and tele != null and tele.type == Threat.Type.PROJECTILE,
		"first fact %s" % [open.get("row", ""), ])
	unit._clear_telegraph()
	unit._facts_end(true)
	unit.phase = unit.Phase.ROAM
	facts.clear()
	kit.line_end = ""

	# A cut costs you only over a gap (design-v3/WORLD-ROSTERS.md): at ground height it grazes.
	await _throw(unit, true, false)
	t.check("over ground it only grazes", unit.throws == 1 and unit.cuts == 0 and unit.grazed == 1 and kit.hooked,
		"throws %d cuts %d grazed %d hooked %s" % [unit.throws, unit.cuts, unit.grazed, kit.hooked])

	unit.throws = 0
	await _throw(unit, true, false, false, unit.GAP_HEIGHT + 2.0)
	t.check("landing cuts once", unit.throws == 1 and unit.cuts == 1 and not kit.hooked and kit.line_end == "line_cutter",
		"throws %d cuts %d hooked %s line_end '%s'" % [unit.throws, unit.cuts, kit.hooked, kit.line_end])

	await _throw(unit, true, true)
	t.check("glide dodges", unit.throws == 2 and unit.cuts == 1 and unit.dodged == 1 and kit.hooked,
		"throws %d cuts %d dodged %d hooked %s" % [unit.throws, unit.cuts, unit.dodged, kit.hooked])

	var before: int = unit.throws
	facts.clear()
	await _throw(unit, true, false, true)
	var last: Dictionary = facts[facts.size() - 1] if not facts.is_empty() else {}
	t.check("knock breaks the wind-up", unit.phase == unit.Phase.ROAM and unit.throws == before and last.get("phase", "") == "cancelled",
		"phase %d throws %d last fact '%s'" % [unit.phase, unit.throws, last.get("phase", "")])
	@warning_ignore("unsafe_method_access")
	unit.free()
	await _on_the_ground()
	await _ahead_of_the_ball()
	await _four_cutters()
	game.free()
	quit(t.verdict())


# A ball on the ground without a line is thrown at as well: the disc comes down where it is, and only one that stays is hit.
func _on_the_ground() -> void:
	for leaves: bool in [false, true]:
		@warning_ignore("unsafe_method_access")
		game.player.set_frozen(false)
		@warning_ignore("unsafe_method_access")
		game.player.reset_to(ball)
		game.player.source.hold = {"brake_held": true}
		await _frames(30)
		var unit: Node3D = _spawn()
		var hits := []
		@warning_ignore("unsafe_method_access", "unsafe_property_access")
		unit.hit_player.connect(func(amount: float, _shove: Vector3) -> void: hits.append(amount))
		var warned := -1
		var on_ball := false
		var air := 0
		for frame in int(LONGEST_S * Engine.physics_ticks_per_second):
			await physics_frame
			@warning_ignore("unsafe_method_access")
			air += int(warned < 0 and not game.player.state.on_floor())
			if warned < 0 and not facts.is_empty():
				warned = frame
				@warning_ignore("unsafe_method_access")
				on_ball = unit.telegraph().contains(game.player.shown_position())
			if warned >= 0 and leaves:
				game.player.source.hold = {"move": Vector2.DOWN}
			@warning_ignore("unsafe_property_access")
			if warned >= 0 and unit.phase == unit.Phase.ROAM:
				break
		var who := "a ball that rolls off" if leaves else "a standing ball"
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.check("%s on the ground is thrown at" % who, warned >= 0 and air == 0 and unit.aim == "landing" and on_ball,
			"frame %d, %d frames off the floor, aim %s, mark on the ball %s" % [warned, air, unit.aim, on_ball])
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.eq("%s is hit" % who, hits, [] if leaves else [unit.LANDING_DAMAGE])
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.eq("%s has dodged the throw" % who, unit.dodged, int(leaves))
		game.player.source.hold = {}
		unit.free()


# It throws at where a rolling ball will be. One that rolls on as it did is hit. One that stops at once was never near the
# mark, so that miss is nobody's dodge.
func _ahead_of_the_ball() -> void:
	var rolls := _level_way() * ROLLS_MPS
	for stops: bool in [false, true]:
		@warning_ignore("unsafe_method_access")
		game.player.set_frozen(false)
		@warning_ignore("unsafe_method_access")
		game.player.reset_to(ball)
		game.player.source.hold = {}
		var unit: Node3D = _spawn()
		var hits := []
		@warning_ignore("unsafe_method_access", "unsafe_property_access")
		unit.hit_player.connect(func(amount: float, _shove: Vector3) -> void: hits.append(amount))
		for frame in 5:
			@warning_ignore("unsafe_method_access")
			game.player.set_velocity_now(rolls + Vector3.DOWN)
			await physics_frame
		_begin(unit)
		@warning_ignore("unsafe_method_access", "unsafe_cast")
		var ring := unit.telegraph() as Telegraph
		@warning_ignore("unsafe_method_access")
		var from: Vector3 = game.player.ball_position()
		if T.plant_active("--plant-aims-here"):
			ring.center = Vector3(from.x, ring.center.y, from.z)
		var ahead: Vector3 = (ring.center - from) * Vector3(1.0, 0.0, 1.0)
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.near("the mark lies where the ball rolls to", ahead.distance_to(rolls * (unit.PRIMARY_WARN + unit.FLIGHT)), 0.0, 0.5)
		for frame in int(LONGEST_S * Engine.physics_ticks_per_second):
			@warning_ignore("unsafe_method_access")
			game.player.set_velocity_now((Vector3.ZERO if stops else rolls) + Vector3.DOWN)
			await physics_frame
			@warning_ignore("unsafe_property_access")
			if unit.phase == unit.Phase.ROAM:
				break
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.eq("a ball that stops far from the mark is not hit" if stops else "a ball that rolls on as it did is hit", hits, [] if stops else [unit.LANDING_DAMAGE])
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.eq("a throw %s is no dodge" % ("that lands far away" if stops else "that hits"), unit.dodged, 0)
		unit.free()


# The way along which the ground under the ball stays most level.
func _level_way() -> Vector3:
	var ways := range(16).map(func(n: int) -> Vector3: return Vector3.FORWARD.rotated(Vector3.UP, TAU * n / 16.0))
	var steps := ways.map(func(way: Vector3) -> float:
		return range(1, 14).map(func(m: int) -> float:
			var at := ball + way * m
			@warning_ignore("unsafe_method_access")
			return absf(game.ctx.terrain.height(at.x, at.z) - ball.y + 1.05)).max())
	return ways[steps.find(steps.min())]


func _four_cutters() -> void:
	@warning_ignore("unsafe_method_access")
	game.player.reset_to(ball)
	game.player.source.hold = {"brake_held": true}
	var crew := []
	for n in 4:
		var off := Vector3(9.0, 0.0, 3.0).rotated(Vector3.UP, 0.25 * n)
		@warning_ignore("unsafe_method_access")
		var unit: Node3D = game.combat.spawn_enemy("line_cutter", game.ctx.terrain.drop_point(ball.x + off.x, ball.z + off.z, 1.5))
		@warning_ignore("unsafe_property_access")
		unit.hp = 100000.0
		crew.append(unit)
	if T.plant_active("--plant-all-throw"):
		@warning_ignore("unsafe_property_access", "unsafe_method_access")
		crew[0].world_root.set_meta(AttackBudget.OFF_META, true)
	var most := 0
	for frame in int(ROUND_S * Engine.physics_ticks_per_second):
		await physics_frame
		@warning_ignore("unsafe_method_access")
		most = maxi(most, crew.filter(func(unit: Node3D) -> bool: return unit.telegraph() != null).size())
	@warning_ignore("return_value_discarded")
	t.eq("no more than two cutters' marks lie at once", most, 2)
	@warning_ignore("unsafe_property_access")
	var throws := crew.map(func(unit: Node3D) -> int: return unit.throws)
	@warning_ignore("return_value_discarded")
	t.check("each of the four gets its throw", throws.min() >= 1, str(throws))
	for unit: Node3D in crew:
		unit.free()
