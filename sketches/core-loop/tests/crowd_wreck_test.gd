# smoke: fixed-fps=60
# guards: src/combat/shell_queue.gd waits goes_first _next
# guards: src/combat/enemy.gd _goes_at_once _come_apart follow_hulk
# guards: src/presentation/machine_body.gd dent_soon dent_now
extends SceneTree

# One slam on twelve machines: all are dead, counted and paid in the tick of the blow. Their bodies are taken apart in that tick and
# the next ones, a few in each, and nobody breaks up later for it. What the player holds comes apart at once.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const ShellQueue := preload("res://src/combat/shell_queue.gd")

const CROWD := 12



# The ball strikes in its own step, in the middle of the tick, so the test does that too.
class Striker extends Node:
	signal struck
	var blow := Callable()

	func _physics_process(_delta: float) -> void:
		if blow.is_valid():
			var now := blow
			blow = Callable()
			now.call()
			struck.emit()


var t := T.new("crowd_wreck_test")
var striker := Striker.new()
var game: Game


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")
func _run() -> void:
	# Without this no machine has a drawn body headless.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	root.add_child(striker)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	await _crowd()
	await _in_hand()
	await _sent_flying()
	await _turns_over()
	await _in_horde()
	quit(t.verdict())


func _stand(count: int) -> Array[Enemy]:
	# A wreck that still flies from the crowd before breaks whom it meets, and that one would come apart first.
	for i in ceili(Weapons.HULK_SECONDS * Engine.physics_ticks_per_second) + 1:
		await physics_frame
	var ball: Vector3 = game.player.ball_position()
	var pack: Array[Enemy] = []
	for i in count:
		var side := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / count)
		pack.append(game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(ball.x + side.x * 9.0, ball.z + side.z * 9.0, 1.0)))
	for i in 20:
		await physics_frame
	for enemy in pack:
		enemy.hp = 1.0
	return pack


func _slam(pack: Array[Enemy]) -> void:
	striker.blow = func() -> void:
		for enemy in pack:
			game.combat.strike(enemy, "slam", 30.0)
	await striker.struck


func _dented(body: MachineBody) -> bool:
	var dent: Variant = body.skin.get_instance_shader_parameter("inst_dent")
	return dent is Vector4 and (dent as Vector4).w > 0.0


func _drivers() -> Array[Node]:
	return root.find_children("LastSecond*", "", true, false).filter(func(node: EnemyClips) -> bool: return node.clip == "death")


func _crowd() -> void:
	var pack := await _stand(CROWD)
	var killed: Array[int] = []
	game.events.enemy_killed.connect(func(_kind: String, _at: Vector3, scrap: int) -> void: killed.append(scrap))
	var kills: int = game.run.kills
	var owed := 0
	var stood: Array[Vector3] = []
	for enemy in pack:
		owed += enemy.scrap_value
	await _slam(pack)
	for enemy in pack:
		stood.append(enemy.global_position)
	t.eq("the blow's own tick counts every machine", [killed.size(), game.run.kills - kills], [CROWD, CROWD])
	t.eq("and owes the scrap of every one", killed.reduce(func(sum: int, scrap: int) -> int: return sum + scrap, 0), owed)
	t.check("they are all dead, and nothing fights or aims at them", pack.all(func(enemy: Enemy) -> bool:
		return enemy.is_dead() and not enemy.is_in_group("enemy") and enemy.collision_layer == 0))
	t.eq("the first one comes apart with the blow, the others wait", [_drivers().size(), ShellQueue.waiting()], [1, CROWD - 1])
	var apart: Array[int] = []
	var moved := 0.0
	for tick in ceili(float(CROWD - 1) / ShellQueue.A_TICK):
		for i in CROWD:
			if is_instance_valid(pack[i]):
				moved = maxf(moved, pack[i].global_position.distance_to(stood[i]))
		await physics_frame
		apart.append(_drivers().size())
	t.check("who waits does not move", moved == 0.0, str(moved))
	t.eq("a few come apart in every tick", apart, [5, 9, 12] as Array[int])
	t.check("no body is left standing", pack.all(func(enemy: Variant) -> bool: return not is_instance_valid(enemy) or enemy.is_queued_for_deletion()))
	t.eq("nobody waits any more", ShellQueue.waiting(), 0)
	await physics_frame
	var bodies := root.find_children("Machine*", "", true, false).filter(func(node: Node) -> bool: return node is MachineBody)
	t.eq("the blow has dented every one", bodies.filter(_dented).size(), CROWD)
	var tags := root.find_children("*", "", true, false).filter(func(node: Node) -> bool:
		return node is EnemyMotion.ShiftOverTag and not node.is_queued_for_deletion())
	t.check("every brass tag is drawn", not tags.is_empty() and tags.all(func(tag: Node) -> bool: return tag.get_child_count() == 1), str(tags.size()))
	var left: Array[int] = []
	for tick in 12:
		left.append(_drivers().size())
		await physics_frame
	# The ball sends a few of them flying, and those turn over in the air for longer.
	var lengths := {}
	for count in left:
		lengths[count] = true
	t.check("all that only fall break up in one tick, whoever waited", left[0] == CROWD and left[-1] < CROWD and lengths.size() == 2, str(left))


# A machine on the line leaves the ball's hand in the tick it breaks, whoever else breaks with it.
func _in_hand() -> void:
	var pack := await _stand(3)
	pack[2].keeps_body = true
	var held: MachineBody = pack[2].seated_clips()
	await _slam(pack)
	t.eq("what the player holds comes apart at once", pack.map(func(enemy: Enemy) -> bool: return enemy.is_queued_for_deletion()), [true, false, true])
	t.check("with the dent of the blow", _dented(held))


# In a horde nobody waits: two pieces stand for each wreck, and they are broken from the dented metal.
func _in_horde() -> void:
	var pack := await _stand(4)
	var bodies := pack.map(func(enemy: Enemy) -> MachineBody: return enemy.seated_clips())
	var world: Node3D = pack[0].world_root
	striker.blow = func() -> void:
		# The fight counts its machines anew in each of its steps, so this holds for the blow alone.
		world.set_meta("horde_active", true)
		for enemy in pack:
			game.combat.strike(enemy, "slam", 30.0)
		world.set_meta("horde_active", false)
	await striker.struck
	t.eq("in a horde nobody waits", ShellQueue.waiting(), 0)
	t.eq("and every one is dented before it breaks", bodies.filter(_dented).size(), pack.size())


# A wreck that the blow sends into others flies, and it goes before the ones that only fall.
func _sent_flying() -> void:
	var pack := await _stand(CROWD)
	var last: Enemy = pack[-1]
	var from := last.global_position
	striker.blow = func() -> void:
		for enemy in pack:
			enemy.take_damage(1.0e6)
		t.check("the blow sends the last one flying", not game.combat.bowl_hulk(last, Vector3.RIGHT, 20.0).is_empty())
	await striker.struck
	await physics_frame
	t.check("it comes apart in the next tick", last.is_queued_for_deletion() and not pack[-2].is_queued_for_deletion())
	var art: Node3D = last.seated_clips().get_parent().get_parent()
	for i in 12:
		await physics_frame
	t.check("and its wreck is on its way", is_instance_valid(art) and art.global_position.distance_to(from) > 0.5,
		"%.2f m" % (art.global_position.distance_to(from) if is_instance_valid(art) else -1.0))


# One that waited while it flew has begun to fall, and still turns over along its way over the ground.
func _turns_over() -> void:
	var one: Enemy = (await _stand(1))[0]
	one.take_damage(1.0e6)
	var art: Node3D = one.seated_clips().get_parent().get_parent()
	one.follow_hulk({"at": one.global_position, "vel": Vector3(20.0, -12.0, 0.0), "radius": 1.0})
	for i in 12:
		await physics_frame
	var up := art.global_basis.y.normalized().y if is_instance_valid(art) else 1.0
	t.check("a falling wreck turns over", up < 0.9, "%.2f" % up)
