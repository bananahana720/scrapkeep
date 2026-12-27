# smoke: fixed-fps=60
extends SceneTree

# In a crowd a dead machine is kept and sent in again as a new one (src/combat/horde_pool.gd). What the player put on
# the old one (an element, a lock, a clip, a line mark) must be gone, or a machine nobody touched arrives frosted.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const CROWD := 30

var t := T.new("pooled_machine_marks_test")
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
	for i in CROWD:
		_spawn("chaser", i, 30.0)
	await _step(3)
	t.check("the crowd is big enough to keep its dead", g.combat.horde_active())
	var field = g.build.field
	await _again("frost", func(old: Node3D): field.touch(old, "frost"),
		func(e: Node3D) -> bool: return field.status_of(e) == "frost")
	await _again("a lock", func(old: Node3D):
			field.touch(old, "arc")
			field.touch(old, "frost")
			for i in 90:
				if field.is_held(old):
					return
				await physics_frame,
		func(e: Node3D) -> bool: return field.is_held(e))
	g.free()
	quit(t.verdict())


func _step(n: int) -> void:
	for i in n:
		await physics_frame


func _spawn(kind: String, i: int, off: float) -> Node3D:
	var way := Vector2.from_angle(i * 2.4) * (off + i)
	var ball: Vector3 = g.player.shown_position()
	return g.combat.spawn_enemy(kind, g.ctx.terrain.drop_point(ball.x + way.x, ball.z + way.y, 2.0))


# Marks one machine, wrecks it and has the park send in the next one, well away from where the first one fell.
func _again(what: String, mark: Callable, marked: Callable) -> void:
	var old := _spawn("lobber", 0, 12.0)
	await _step(3)
	old.hp = 9999.0
	await mark.call(old)
	t.check("%s is on the first machine" % what, marked.call(old))
	var id := old.get_instance_id()
	g.combat.strike(old, "ram", 999999.0)
	await _step(2)
	var next := _spawn("lobber", 3, 60.0)
	if t.check("the same body comes back after %s" % what, next.get_instance_id() == id):
		t.check("the new machine arrives without %s" % what, not marked.call(next))
		next.free()
