extends SceneTree

# The engine reads one step of a body's movement as its speed. A machine that is set down somewhere else in a single
# step (lifted, turned, turned with a part far out, or jumped 1.30 m as a lobber in the Pit did) never throws a ball
# resting beside it. A ball that rams or lands on a machine strikes it exactly once, whichever step the machine jumps
# in. How it leaves is judged by rate: at 90 Hz, the game's own, as from one that stands; at 60 and 120 Hz to the right
# side, not nearly stopped and not faster than it came. A ball that rests or rolls away strikes nothing.
# One test for the resting ball and one for each rate of rams and stomps, so that each part is over long before the
# runner's limit.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SnapGuard := preload("res://src/movement/snap_guard.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PIT_JUMP := Vector3(0.071663, 0.342041, 1.249008)
const HALF := Vector3(1.2, 2.0, 1.2)
const ARM_OUT := 9.0
const SLACK := 3.0
const RAM := 25.0
const AFTER := 12
# project.godot, physics/common/physics_ticks_per_second.
const GAME_HZ := 90

var t
var game
var spot := Vector3.ZERO
var running := ""
var strikes: Array[String] = []


# The guard with one planted fault.
class Faulty:
	extends SnapGuard

	var fault := ""

	func _tell(body: PhysicsBody3D, side: Vector3) -> void:
		var player := get_parent()
		if fault == "--plant-untold":
			return
		if fault == "--plant-tells-all" and _exceptions.releasing(body) and not _told.has(body.get_instance_id()):
			_told[body.get_instance_id()] = true
			player.touch_body(body, side)
			return
		var told: bool = _told.has(body.get_instance_id())
		super(body, side)
		if told or not _told.has(body.get_instance_id()):
			return
		if fault == "--plant-stopped":
			player.set_velocity_now(side.normalized() * 0.5)
		elif fault == "--plant-thrown":
			player.set_velocity_now(side.normalized() * RAM * 2.0)

	func _side(body: PhysicsBody3D, stood: Vector3) -> Vector3:
		var side := super(body, stood)
		if fault == "--plant-flat-side":
			return -get_parent().pre_contact_velocity()
		return -side if fault == "--plant-wrong-side" else side


const FAULTS := ["--plant-untold", "--plant-tells-all", "--plant-stopped", "--plant-thrown", "--plant-flat-side", "--plant-wrong-side"]


# SolidWatch ends a headless run at the first throw. The case it stopped in is the red one.
func _finalize() -> void:
	if running != "":
		t.check(running, false, "the run was stopped by a solid contact")
		t.verdict()


func _open(suite: String) -> bool:
	t = T.new(suite)
	if t.refused:
		return false
	await _boot()
	return true


func _rate(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	# The new rate reaches the steps already queued for this frame one frame late.
	while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
		await physics_frame


func _all_rests(hz: int) -> void:
	await _rate(hz)
	var beside := HALF.x + Tuning.RADIUS
	# Each machine touches the ball before it moves: that is what throws a resting one.
	await _rest(hz, "lifted", Vector3(0.0, -HALF.y * 2.0, 0.4), func(m): m.global_position.y += 2.5)
	await _rest(hz, "turned", Vector3(0.9, 0.0, -beside), func(m): m.rotate_y(PI * 0.25))
	await _rest(hz, "turned with a part far out", Vector3(-ARM_OUT, 0.0, -Tuning.RADIUS - 0.5), func(m): m.rotate_y(-0.2), true)
	await _rest(hz, "jumped 1.30 m", Vector3(0.0, 0.0, -beside), func(m): m.global_position += PIT_JUMP)
	await _leaving(hz)
	running = ""


# Rams and stomps at one rate, each from every start in `starts`: how much farther off the ball begins decides how deep
# it is in the machine when the engine first sees the two meet.
func _all_strikes(hz: int, starts: Array) -> void:
	await _rate(hz)
	for more in starts:
		for kind in ["lobber", "chaser"]:
			await _struck(hz, "ram", kind, Vector3(0.0, 0.0, -10.0 - more), Vector3(0.0, 0.0, RAM), more)
			await _struck(hz, "stomp", kind, Vector3(0.0, 9.0 + more, 0.0), Vector3(0.0, -RAM, 0.0), more)
	running = ""


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	for child in game.player.get_children():
		if is_instance_of(child, SnapGuard):
			var fault := FAULTS.filter(T.plant_active)
			if not fault.is_empty():
				var faulty := Faulty.new(game.player.body(), game.player.exceptions)
				faulty.fault = fault[0]
				game.player.add_child(faulty)
			if not fault.is_empty() or T.plant_active("--plant-no-guard"):
				child.free()
	game.player.struck.connect(func(_enemy: Node3D, kind: String, _force: float): strikes.append(kind))
	var home: Vector3 = game.ctx.terrain.spawn_point(1)
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 2.0, 80.0)
	shape.shape = box
	slab.add_child(shape)
	root.add_child(slab)
	slab.global_position = Vector3(home.x, home.y + 60.0, home.z)
	spot = slab.global_position + Vector3.UP * (1.0 + Tuning.RADIUS)


# A real machine that only this test moves, its feet on the slab.
func _machine(offset: Vector3, arm := false, kind := "lobber") -> Node3D:
	var machine: Node3D = game.combat.spawn_enemy(kind, spot + offset + Vector3.UP * 20.0)
	machine.hp = 100000.0
	machine.set_physics_process(false)
	if arm:
		var part := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0, 2.0, 1.0)
		part.shape = box
		part.position = Vector3(ARM_OUT, 0.0, 0.0)
		machine.add_child(part)
	machine.global_position = spot + offset + Vector3.UP * (machine.half_height - Tuning.RADIUS + 0.02)
	return machine


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _rest(hz: int, how: String, offset: Vector3, move: Callable, arm := false) -> void:
	running = "%d Hz %s: the resting ball is not thrown" % [hz, how]
	game.player.reset_to(spot + Vector3.FORWARD * 30.0)
	var machine := _machine(offset, arm)
	await _ticks(4)
	# The lifted machine waits in the slab under the ball.
	game.player.reset_to(spot)
	await _ticks(6)
	strikes.clear()
	var before: float = game.player.state.velocity.length()
	move.call(machine)
	var fastest := 0.0
	for i in 30:
		await physics_frame
		fastest = maxf(fastest, game.player.state.velocity.length())
	t.check(running, before <= SLACK and fastest <= SLACK, "%.2f m/s before, at most %.2f after" % [before, fastest])
	t.check("%d Hz %s: the resting ball strikes nothing" % [hz, how], strikes.is_empty(), str(strikes))
	machine.free()
	await _ticks(2)


# The ball comes in at speed. The machine jumps at it in each step around the contact, one pass for each.
func _struck(hz: int, blow: String, kind: String, from: Vector3, velocity: Vector3, more: float) -> void:
	var name := "%d Hz %s %s from %.2f m more" % [hz, blow, kind, more]
	running = name + ": standing it is struck once"
	var standing := await _pass(kind, from, velocity, -1)
	if not t.check(running, standing.strikes == [blow], str(standing)):
		return
	for early in range(-2, 5):
		running = "%s: jumping %d steps before the contact it is struck once" % [name, early]
		var jumped := await _pass(kind, from, velocity, standing.met - early)
		t.check(running, jumped.strikes == [blow], "%s, standing after %d steps" % [jumped, standing.met])
		if early < 0 or jumped.met == 0:
			continue
		# It bounces off to the side it came from. A ram on a machine too light to throw the ball back may go on through
		# at its own speed instead.
		var back := -velocity.normalized()
		var through: bool = blow == "ram" and kind == "chaser" \
			and _like(-jumped.after.dot(back), RAM) and _like(jumped.after.length(), RAM)
		var out: float = jumped.after.length()
		var usual: float = standing.after.length()
		var detail := "%s, standing %s, %s" % [jumped.after, standing.after,
			"on through it" if through else "%+.1f %%" % ((out / usual - 1.0) * 100.0)]
		if hz == GAME_HZ:
			t.check("%s: jumping %d steps before the contact the ball leaves as usual" % [name, early],
				through or (_like(jumped.after.dot(back), standing.after.dot(back)) and _like(out, usual)), detail)
		t.check("%s: jumping %d steps before the contact the ball leaves to the right side" % [name, early],
			through or jumped.after.dot(back) > 0.0, detail)
		t.check("%s: jumping %d steps before the contact the ball is not nearly stopped" % [name, early],
			out >= usual * 0.5, detail)
		t.check("%s: jumping %d steps before the contact the ball is not faster than it came" % [name, early],
			jumped.fastest <= RAM + 0.1, "%s, at most %.2f m/s" % [detail, jumped.fastest])


func _like(got: float, want: float) -> bool:
	return absf(got - want) <= absf(want) * 0.1


# One pass: the step of the first strike (0 for none), all strikes until long after it, the ball's velocity shortly after
# it, and its highest speed from then on.
func _pass(kind: String, from: Vector3, velocity: Vector3, jump_on: int) -> Dictionary:
	var machine := _machine(Vector3.ZERO, false, kind)
	game.player.reset_to(spot + from + Vector3.FORWARD * 20.0)
	await _ticks(4)
	strikes.clear()
	game.player.reset_to(spot + from, velocity)
	var met := 0
	var after := Vector3.ZERO
	var fastest := 0.0
	var hz := Engine.physics_ticks_per_second
	for i in range(1, hz + 1):
		if i == jump_on:
			machine.global_position += Vector3(PIT_JUMP.x, PIT_JUMP.y, -PIT_JUMP.z)
		await physics_frame
		if met == 0 and not strikes.is_empty():
			met = i
		if met > 0:
			fastest = maxf(fastest, game.player.state.velocity.length())
		# The same moment after the strike at every rate.
		if met > 0 and i == met + roundi(AFTER * hz / 120.0):
			after = game.player.state.velocity
	machine.free()
	await _ticks(2)
	return {"met": met, "strikes": strikes.duplicate(), "after": after, "fastest": fastest}


# The machine jumps into the ball from behind while the ball rolls away from it.
func _leaving(hz: int) -> void:
	running = "%d Hz a ball rolling away strikes nothing and keeps its speed" % hz
	var machine := _machine(Vector3(0.0, 0.0, -HALF.x - Tuning.RADIUS - 0.5))
	game.player.reset_to(spot, Vector3(0.0, 0.0, RAM))
	strikes.clear()
	machine.global_position += PIT_JUMP
	var slowest := INF
	var fastest := 0.0
	for i in 20:
		await physics_frame
		var speed: float = game.player.state.velocity.z
		slowest = minf(slowest, speed)
		fastest = maxf(fastest, speed)
	t.check(running, strikes.is_empty() and slowest >= RAM - SLACK and fastest <= RAM + SLACK,
		"%s, %.2f to %.2f m/s" % [strikes, slowest, fastest])
	machine.free()
	await _ticks(2)
