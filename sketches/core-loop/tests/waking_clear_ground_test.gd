# smoke: fixed-fps=15
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

# Two rules for the whole fight of the Waking, from floor one to the top of the ramp, floor changes
# in the middle of a blow included. Two different dangers never lie on the same ground at the same
# time. And no machine of the fight stands where the ball cannot get to it.
# The broom's strip alone wears the broad bars, for it must read without colour. Only a falling slab is tall.
# --plant-plain-strip takes the bars off it.
# --plant-second-danger lays a ring under the ball while another mark is lit.
# --plant-far-machine puts a machine eighty metres out.
# PLANT --plant-far-machine -> [no machine of the fight stands outside of the rim]

const SECONDS := 15.0
# The ball gets as far as the bank carries it. Everything it could be asked to meet is nearer.
const RIM := 36.0
const STEP := 1.5

var t
var game
var boss
var ball
var f: Floors
var source := Intent.Scripted.new()
var crossed: Array[String] = []
var far: Array[String] = []
var kinds := {}
var together := 0
var odd := {}
var unsigned := {}
var carts := 0
var _planted: Node3D


func _initialize() -> void:
	t = T.new("waking_clear_ground_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	ball.source = source
	for phase in [1, 2, 3, 4]:
		if phase > 1:
			await _in_the_middle_of_a_blow()
			boss.jump_to_phase(phase)
		await _play(phase)
	t.check("every danger of the fight was seen", ["waking_bite", "waking_fall", "waking_broom"].all(func(id): return kinds.has(id)), str(kinds))
	t.check("every danger says that a boss strikes it", unsigned.is_empty(), str(unsigned))
	t.check("two different dangers never lie on the same ground", crossed.is_empty(), "%d times: %s" % [crossed.size(), crossed.slice(0, 3)])
	t.check("each danger wears its own shape, and only a slab comes from above", odd.is_empty(), str(odd))
	t.check("the carts of the crew were on their way", carts > 100, "%d looks" % carts)
	t.check("no machine of the fight stands outside of the rim", far.is_empty(), "%d looks: %s" % [far.size(), far.slice(0, 3)])
	t.check("nothing has to be beaten but the floors", _others().is_empty(), str(_others()))
	game.free()
	quit(t.verdict())


func _play(phase: int) -> void:
	f = boss.floors
	if phase == 4:
		ball.reset_to(boss.arena_center() + f.ramp_at(0.3) + Vector3.UP * 1.5, Vector3.ZERO)
	if T.plant_active("--plant-far-machine") and phase == 2:
		game.ctx.spawner.spawn_enemy("chaser", boss.arena_center() + Vector3.RIGHT * 80.0)
	for tick in roundi(SECONDS * Engine.physics_ticks_per_second):
		game.run.hp = game.run.max_hp
		source.hold = {"move": Vector2(0, 1)}
		# Round the shaft, so the marks lie ahead of a rolling ball.
		var here: Vector3 = (ball.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)
		var on := here.normalized().cross(Vector3.UP) - here.normalized() * clampf((here.length() - 17.0) * 0.1, -0.8, 0.8)
		if phase == 4:
			on = f.ramp_line.rotated(Vector3.UP, f.ride_angle + 0.35 + PI * 0.5)
		game.ctx.camera.yaw = atan2(-on.x, -on.z)
		# The work goes on as fast as the crew mends it, so no floor opens and no crew stands idle.
		if tick % 90 == 0 and phase in [2, 3] and f.repairs.size() < 3 and f.swept < Floors.THROWN - 1:
			f.strike(Floors.spoke(tick / 90 % Floors.LEAVES) * Floors.RING, true, 0.0)
		await physics_frame
		_look(tick)


# Goes to the next floor while a mark is lit.
func _in_the_middle_of_a_blow() -> void:
	for tick in 8 * Engine.physics_ticks_per_second:
		if boss.blow() != null or not boss.active_hazards().is_empty():
			return
		await physics_frame
		_look(1)


func _look(tick: int) -> void:
	var lit := _marks()
	for mark in lit:
		kinds[String(mark.attack_id)] = kinds.get(String(mark.attack_id), 0) + 1
		if not Roster.is_warden_or_boss(mark.struck_by):
			unsigned[String(mark.attack_id)] = mark.struck_by
		var broom: bool = mark.attack_id == "waking_broom"
		if broom and T.plant_active("--plant-plain-strip"):
			mark.hatched = false
		var broad := GroundLight.kind_of(mark.descriptor()) == GroundLight.HATCH
		if broad != broom or mark.tall != (mark.attack_id == "waking_fall"):
			odd[String(mark.attack_id)] = "bars %s, tall %s" % [broad, mark.tall]
	if T.plant_active("--plant-second-danger") and tick % 60 == 0 and lit.size() > 0:
		var second := Hazard.new()
		second.ground = Callable(boss, "ground_height_at")
		var at: Vector3 = ball.shown_position()
		second.commit_annulus("planted", Hazard.Threat.Type.INSTANT, Vector3(at.x, boss.ground_height_at(at), at.z), Vector2(0.0, 12.0), 2.0, 1.0, 0.1)
		game.ctx.root.add_child(second)
		if is_instance_valid(_planted):
			_planted.queue_free()
		_planted = second
	for i in lit.size():
		for j in range(i + 1, lit.size()):
			if lit[i].attack_id != lit[j].attack_id:
				together += 1
				var both := _shared(lit[i], lit[j])
				if both > 0:
					crossed.append("%s and %s, %d places" % [lit[i].attack_id, lit[j].attack_id, both])
	for body in _others():
		_near(body)
	for cart in boss.find_children("Cart_*", "Node3D", true, false):
		if cart.is_visible_in_tree():
			carts += 1
			_near(cart)


func _near(body: Node3D) -> void:
	var off: Vector3 = (body.global_position - boss.arena_center()) * Vector3(1, 0, 1)
	if off.length() > RIM:
		far.append("%s %.0f m out" % [body.name, off.length()])


# Everything on the enemies' side but the great machine itself.
func _others() -> Array:
	return get_nodes_in_group("enemy").filter(func(body): return body != boss.warden and is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_visible_in_tree())


# Whoever laid it: every mark in the game that is lit.
func _marks() -> Array:
	return game.ctx.root.get_children().filter(func(node): return node.get_script() == Hazard and not node.is_queued_for_deletion() and not node.is_done())


# In how many places both marks lie, on a raster over the floor.
func _shared(one, two) -> int:
	var both := 0
	var x := -RIM
	while x <= RIM:
		var z := -RIM
		while z <= RIM:
			var at: Vector3 = boss.arena_center() + Vector3(x, 0, z)
			at.y = boss.ground_height_at(at) + 0.5
			both += int(one.contains(at) and two.contains(at))
			z += STEP
		x += STEP
	return both
