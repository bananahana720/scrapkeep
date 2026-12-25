# PLANT --plant-no-red -> [mag trapper burns red on the strike]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Palette := preload("res://src/core/palette.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const T := preload("res://tests/support/t.gd")

# FX-05 follow-ups: the attacks whose hit comes at a moment their warning never reaches still
# leave the landing (Telegraph.land()), and the mag trapper's discs take the release flash.
# - land() draws a landing at any progress, once per call, and nothing for a mark that is not
#   hostile; set_progress still lands once.
# - In a live game a bola thrower's and a line cutter's throw each leave a landing as the
#   bola or disc arrives, and a jolt layer's held field leaves one per pulse and none as its
#   warning ends (it cannot jolt then).
# - The mag trapper is a crew machine: its lamp burns red with the strike and is warm again after. Its
#   old body, behind the "machines off" switch: the discs go HAZARD with the body and settle to white.
# Evidence limit: node counts and material state in a headless run, not a rendered still.

class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0


var game
var t := T.new("landing_owner_test")
var ball := Vector3.ZERO
var _flashes := 0


func _initialize() -> void:
	_run.call_deferred()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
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
	await _ticks(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)
	game.player.set_frozen(true)
	game.ctx.root.child_entered_tree.connect(func(node: Node):
		if node is Threat.Flash:
			_flashes += 1)


func _run() -> void:
	_check_land()
	await _boot()
	for kind in ["bola_thrower", "line_cutter"]:
		var landed := await _attack(kind, 600, func(unit): return unit.phase == unit.Phase.ROAM and _flashes > 0)
		t.check("%s lands once" % kind, landed == 1, "%d landings from one throw" % landed)
	# The mat cannot jolt as its warning ends, so only its pulses land.
	var pulses := await _attack("jolt_layer", 900, func(unit): return unit.field != null and unit.field.pulses >= 2)
	t.check("jolt layer lands per pulse only", pulses == 2, "%d landings for two pulses (want 2, none at the warning's end)" % pulses)
	# Without a window the machines stand still unless a test asks them to play.
	EnemyClips.headless = true
	await _mag_machine()
	EnemyClips.reset_for_tests()
	MachineBody.enabled = false
	await _mag_discs()
	MachineBody.enabled = true
	game.free()
	quit(t.verdict())


func _check_land() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ring: Node3D = Telegraph.ring(world, FlatGround.new(), Threat.Type.INSTANT, Vector3.ZERO, 4.0)
	ring.set_progress(0.4)
	var before := world.get_child_count()
	ring.land()
	ring.land()
	t.check("land at any progress", world.get_child_count() == before + 2, "two calls at 40 percent, %d landings" % (world.get_child_count() - before))
	ring.set_progress(1.0)
	before = world.get_child_count()
	ring.set_progress(1.0)
	t.check("set_progress lands once", world.get_child_count() == before, "a second live tick leaves no landing")
	var field: Node3D = Telegraph.ring(world, FlatGround.new(), Threat.Type.INSTANT, Vector3(30.0, 0.0, 0.0), 4.0, 3.5, Palette.SAND)
	before = world.get_child_count()
	field.land()
	t.check("harmless never lands", world.get_child_count() == before, "a bone field")
	world.free()


# One unit of `kind` beside the ball, its attack started by hand and run until done(unit) or
# `limit` ticks; returns how many landings appeared meanwhile.
func _attack(kind: String, limit: int, done: Callable) -> int:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _ticks(2)
	var at := Vector3(ball.x + 9.0, 0.0, ball.z + 3.0)
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.5
	var unit = game.combat.spawn_enemy(kind, at)
	unit.hp = 100000.0
	unit._rest = 99.0
	unit.phase = unit.Phase.ROAM
	_flashes = 0
	unit._warn(unit._flat_to_ball())
	for i in limit:
		game.player.reset_to(ball)
		game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
		if not is_instance_valid(unit) or done.call(unit):
			break
	var seen := _flashes
	if is_instance_valid(unit):
		unit.free()
	return seen


# 0 is the warm light, 1 the red. A lamp that was never lit has no value yet.
func _red(unit) -> float:
	var red = unit.machine.skin.get_instance_shader_parameter("inst_lamp")
	return 0.0 if red == null or T.plant_active("--plant-no-red") else float(red)


func _mag_machine() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var unit = game.combat.spawn_enemy("mag_trapper", game.ctx.terrain.drop_point(ball.x + 9.0, ball.z + 3.0, 1.5))
	if t.check("mag trapper is a machine", unit.machine != null):
		var before := _red(unit)
		var burning := 0.0
		var struck := false
		for i in 900:
			game.player.reset_to(ball)
			game.player.set_velocity_now(Vector3.ZERO)
			await _ticks(1)
			if unit.phase == unit.Phase.LIVE:
				struck = true
				burning = maxf(burning, _red(unit))
			elif struck:
				break
		t.check("mag trapper burns red on the strike", before == 0.0 and burning > 0.99, "%.2f, then %.2f, struck %s" % [before, burning, struck])
		for i in 900:
			await _ticks(1)
			if unit.phase == unit.Phase.ROAM and _red(unit) < 0.01:
				break
		t.check("mag trapper's lamp is warm again after", _red(unit) < 0.01, "%.2f" % _red(unit))
	unit.free()


func _mag_discs() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var at := Vector3(ball.x + 9.0, 0.0, ball.z + 3.0)
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.5
	var unit = game.combat.spawn_enemy("mag_trapper", at)
	unit.set_physics_process(false)
	await _ticks(1)
	unit._atk = {"instance": 99, "row": "E05", "phase": unit.PHASE_WINDUP, "managed": false, "tele": null, "geometry": {}, "progress": 1.0}
	unit._facts_phase(unit.PHASE_STRIKE)
	unit._update_flash(1.0 / 90.0)
	var disc: StandardMaterial3D = unit._disc_material
	var lit := disc != null and disc.emission == Palette.HAZARD and disc.albedo_color.is_equal_approx(Color.WHITE.lerp(Palette.HAZARD, unit.STRIKE_TINT))
	for i in unit.STRIKE_FRAMES + 2:
		unit._update_flash(1.0 / 90.0)
	var rest := disc != null and disc.albedo_color.is_equal_approx(Color.WHITE) and not disc.emission_enabled
	t.check("mag trapper discs flash", lit and rest, "HAZARD on the strike %s, plain white after %s" % [lit, rest])
	unit._facts_phase(unit.PHASE_RECOVER)
	unit._atk["phase"] = unit.PHASE_WINDUP
	unit._facts_phase(unit.PHASE_STRIKE)
	unit.flash()
	unit._update_flash(1.0 / 90.0)
	var hit: bool = disc.emission != Palette.HAZARD and not unit.strike_flashing()
	t.check("hit flash wins on the discs", hit, "a hit during the strike keeps the hit's look")
	unit.free()
