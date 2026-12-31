# smoke: timeout=120s
extends SceneTree
# guards: src/movement/fast_solids.gd _physics_process
# guards: src/combat/chaser.gd _begin_vault
# guards: src/movement/exception_hold.gd lend

# A machine that comes at the ball faster than FastSolids.THROWS_MPS lets it pass, whoever moves it, and is solid again
# afterwards. A slower one strikes it as ever. In the first park, at 60, 90 and 120 Hz.
# --plant=off takes the rule away: the fast ones must then strike the ball and end the run.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const FastSolids := preload("res://src/movement/fast_solids.gd")
const T := preload("res://tests/support/t.gd")

const OPEN := Vector3(60.0, 0.0, 40.0)
const START_M := 12.0
const FAST := 90.0
# An ordinary walk at the ball. From FastSolids.THROWS_MPS on it lets the ball pass.
const SLOW := 13.0
# A jump at the ball.
const JUMP := 15.0
# In the time that takes, the slope alone gives the ball 1.1 m/s.
const ROLLS := 2.0
const RAM := 30.0
# A ram at this speed takes about half of a chaser's own health: a second one would end it.
const CRUISE := 14.0
const OWN_HP := 60.0
# Light ones: the ball's front sphere reaches them again in the next steps.
const LIGHT := ["crew_fitter", "swarm_remnant"]
const AFTER_S := 0.4

var t := T.new("fast_solids_test")
var game
# How often the air of a machine that passes has been heard.
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.events.machine_passed.connect(func(_at: Vector3): _passed += 1)
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	if T.plant_active("--plant=off"):
		for child in game.player.get_children():
			if child is FastSolids:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		for row in [["along the ground", Vector3.RIGHT, 0.0], ["from above", Vector3.DOWN, 0.0], ["by its turn", Vector3.ZERO, 40.0]]:
			var seen := await _pass(row[1] * FAST, row[2], hz)
			var label := "%d Hz, fast %s: " % [hz, row[0]]
			t.check(label + "the ball is not moved", seen["ball"] < 0.3, "%.2f m/s" % seen["ball"])
			t.check(label + "it lets the ball pass and is solid again after", seen["lent"] and not seen["still_lent"], str(seen))
			t.eq(label + "its air is heard once", seen["heard"], 1)
		var jump := await _pass(Vector3.RIGHT * JUMP, 0.0, hz)
		t.check("%d Hz, as fast as a jump: the ball is not thrown" % hz, jump["ball"] < ROLLS and jump["lent"] and not jump["still_lent"], str(jump))
		var slow := await _pass(Vector3.RIGHT * SLOW, 0.0, hz)
		var ram := await _ram("chaser", hz, RAM, 1.0e7)
		var own := await _ram("chaser", hz, CRUISE, OWN_HP)
		t.check("%d Hz: with its own health it takes one ram and lives through it" % hz, own["lent"] and own["rams"] == 1 and own["hurt"] and own["lives"], str(own))
		for kind in LIGHT:
			var light := await _ram(kind, hz, CRUISE, 0.0)
			t.check("%d Hz: a %s with its own health is struck once" % [hz, kind], light["rams"] == 1, str(light))
		t.check("%d Hz: the ball's ram on a machine that lets it pass lands, once" % hz, ram["lent"] and ram["rams"] == 1 and ram["hurt"], str(ram))
		t.check("%d Hz: and the ball keeps its speed" % hz, ram["kept"] > 0.95, "%.0f %%" % (100.0 * ram["kept"]))
		t.check("%d Hz, slow: it is solid all the while and strikes" % hz, not slow["lent"] and slow["ball"] > 5.0, str(slow))
		t.eq("%d Hz: no air of one that is rammed or strikes" % hz, [ram["heard"], own["heard"], slow["heard"]], [0, 0, 0])
	Engine.physics_ticks_per_second = original
	game.free()
	quit(t.verdict())


# Rolls the ball at ram speed into a machine that comes at it on the same line, too fast to be solid.
func _ram(kind: String, hz: int, speed: float, health: float) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_passed = 0
	var home: Vector3 = game.ctx.terrain.spawn_point(1) + OPEN
	var spot: Vector3 = game.ctx.terrain.drop_point(home.x, home.z, 1.0)
	var rolls := Vector3.RIGHT * speed
	game.player.reset_to(spot, rolls)
	var machine = game.combat.spawn_enemy(kind, spot + Vector3.RIGHT * 20.0)
	machine.set_physics_process(false)
	machine.set_process(false)
	if health > 0.0:
		machine.hp = health
	health = machine.hp
	var hits := []
	var told := func(_enemy: Node3D, how: String, _force: float): hits.append(how)
	game.player.struck.connect(told)
	for i in 3:
		await physics_frame
	var before: float = game.player.planar_velocity().length()
	var lent := false
	var kept := 0.0
	var past := roundi(20.0 / (FAST + speed) * 2.0 * hz)
	for i in past + roundi(AFTER_S * hz):
		if i == past:
			kept = game.player.planar_velocity().length() / before
		if not is_instance_valid(machine):
			await physics_frame
			continue
		var ball: Vector3 = game.player.ball_position()
		machine.global_position = Vector3(machine.global_position.x - FAST / hz, ball.y, ball.z)
		await physics_frame
		lent = lent or game.player.exceptions.lent(machine)
	game.player.struck.disconnect(told)
	var here: bool = is_instance_valid(machine)
	var out := {"lent": lent, "rams": hits.size(), "hurt": not here or machine.hp < health, "lives": here and machine.hp > 0.0,
		"kept": kept, "heard": _passed}
	if here:
		machine.free()
	out["heard"] = _passed
	return out


# Carries a machine past the resting ball, straight or by a turn on a long arm, and says what the ball did.
func _pass(velocity: Vector3, turn: float, hz: int) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_passed = 0
	var home: Vector3 = game.ctx.terrain.spawn_point(1) + OPEN
	var spot: Vector3 = game.ctx.terrain.drop_point(home.x, home.z, 1.0)
	game.player.reset_to(spot)
	for i in hz:
		await physics_frame
	spot = game.player.ball_position()
	var machine = game.combat.spawn_enemy("chaser", spot + Vector3.BACK * 30.0)
	machine.set_physics_process(false)
	machine.set_process(false)
	machine.hp = 1.0e7
	var out := {"ball": 0.0, "lent": false, "still_lent": true}
	var arm := Vector3.ZERO
	if turn > 0.0:
		# The hull stands on its spot. A bar on it, 4 m out, comes round.
		var bar := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.0, 1.0, 4.0)
		bar.shape = box
		bar.position = Vector3(0.0, 0.0, 4.0)
		machine.add_child(bar)
		arm = Vector3(0.0, 0.2, -4.5)
		machine.global_transform = Transform3D(Basis(Vector3.UP, PI), spot + arm)
	else:
		machine.global_position = spot - velocity.normalized() * START_M
	for i in 3:
		await physics_frame
	var rolls: Vector3 = game.player.planar_velocity()
	var steps := roundi(2.0 * START_M / FAST * hz) if turn > 0.0 else roundi(2.0 * START_M / velocity.length() * hz)
	for i in steps:
		await physics_frame
		if not is_instance_valid(machine):
			break
		if turn > 0.0:
			machine.global_transform = Transform3D(Basis(Vector3.UP, PI + turn * i / hz * float(i > 1)), spot + arm)
		else:
			machine.global_position = spot + velocity * (float(i) / hz) - velocity.normalized() * START_M
		out["ball"] = maxf(out["ball"], game.player.planar_velocity().distance_to(rolls))
		out["lent"] = out["lent"] or game.player.exceptions.lent(machine)
	if is_instance_valid(machine):
		machine.global_position = spot + Vector3(0.0, 0.0, 20.0)
		for i in 4:
			await physics_frame
			out["ball"] = maxf(out["ball"], game.player.planar_velocity().distance_to(rolls) if out["lent"] else 0.0)
		out["still_lent"] = game.player.exceptions.lent(machine)
		machine.free()
	out["heard"] = _passed
	return out
