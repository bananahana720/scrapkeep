# smoke: fixed-fps=60
extends SceneTree
# guards: src/combat/dispatcher.gd _go_live _take_on
# guards: src/combat/enemy.gd _release_status_rig_to_pool

# In a crowd a dead machine is kept and sent in again as a new one (src/combat/horde_pool.gd). The new one must not
# belong to whoever had the old one: a place to stay counts the machines it called, a dispatcher the ones it dropped.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const T := preload("res://tests/support/t.gd")

const CROWD := 30


# Only counts what it called; its own day in the park is not part of this.
class Place extends StayPlace:
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED

	func standing(tag: String) -> int:
		return _standing_of(tag)


var t := T.new("pooled_machine_tags_test")
var g


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	await process_frame
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.run.set_max_hp(999999.0)
	await _step(15)
	await _reborn()
	g.free()
	quit(t.verdict())


func _step(n: int) -> void:
	for i in n:
		await physics_frame


func _spawn(kind: String, i: int) -> Node3D:
	var way := Vector2.from_angle(i * 2.4) * (25.0 + i)
	var ball: Vector3 = g.player.shown_position()
	return g.combat.spawn_enemy(kind, g.ctx.terrain.drop_point(ball.x + way.x, ball.z + way.y, 2.0))


func _reborn() -> void:
	var fresh := _spawn("chaser", 0)
	await _step(3)
	var born_with := fresh.get_meta_list()
	fresh.free()

	# A dispatcher drops a machine on the ball by itself.
	var ball: Vector3 = g.player.shown_position()
	var dispatcher = g.combat.spawn_enemy("dispatcher", g.ctx.terrain.drop_point(ball.x + 14.0, ball.z + 4.0, 0.0))
	var dropped: Array = []
	dispatcher.dispatched.connect(func(add: Node3D): dropped.append(add))
	for i in 900:
		if not dropped.is_empty():
			break
		g.player.reset_to(ball)
		await physics_frame
	if not t.check("the dispatcher drops a machine", not dropped.is_empty()):
		return
	dispatcher.set_physics_process(false)
	var old: Node3D = dropped[0]
	for i in CROWD:
		_spawn("chaser", i + 1)
	await _step(3)
	t.check("the crowd is big enough to keep its dead", g.combat.horde_active())
	var stay := Place.new()
	root.add_child(stay)
	var foreman = g.combat.spawn_enemy("foreman", old.global_position + Vector3(4.0, 1.0, 0.0))
	for i in 120:
		if old in foreman.crew:
			break
		await physics_frame
	t.check("the foreman hires it", old in foreman.crew)
	# What the park writes on a machine a place has called.
	old.set_meta("called_by", "stay_0#1.")
	t.eq("the place counts the machine it called", stay.standing("stay_0#"), 1)
	t.eq("the dispatcher counts the machine it dropped", dispatcher.standing_adds(), 1)

	var id := old.get_instance_id()
	g.combat.strike(old, "ram", 99999.0)
	await _step(3)
	var again: Node3D = null
	for i in 8:
		var next := _spawn("chaser", CROWD + 5 + i)
		if next.get_instance_id() == id:
			again = next
			break
	if t.check("the dead machine is sent in again as a new one", again != null):
		t.eq("the place no longer counts it", stay.standing("stay_0#"), 0)
		t.eq("nor does the dispatcher", dispatcher.standing_adds(), 0)
		await _step(3)
		var left := Array(again.get_meta_list()).filter(func(tag): return not tag in born_with)
		t.eq("it carries nothing a fresh machine does not", left, [])
	stay.free()
