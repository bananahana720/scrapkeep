extends SceneTree

# How long a crowd leaves the ball alone in a real park, and why.
#   godot --headless --path sketches/core-loop --fixed-fps 90 -s res://tools/crowd_silence.gd -- --stage=3 --want=0 --seed=101
# The ball rolls --gather=180 seconds unhurt while the park's own machines arrive. Then it stands (--want=0) or
# rolls on at --want m/s for --secs=60. Silence is the time between two damaging blows by machines, first and last
# stretch included. "S" rows say once a second what a silence over 3 s waits for. "G" is the ride's result.
# "J" rows name a machine that is solid and moves further in one step than the ball may ever be touched at (60 m/s).
# idle is the longest time in which no machine held a turn to attack. Swarms and a few others strike without one.
# --plant=stuck holds the first in the queue still: the ride must then be red.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Budget := preload("res://src/combat/attack_budget.gd")
const Book := preload("res://src/combat/landing_book.gd")
const Roster := preload("res://src/combat/roster.gd")
const HZ := 90
const CIRCLE_M := 35.0
const REACH_M := 40.0
const LONGEST_S := 5.0
const ROWS_AFTER_S := 3.0

var game
var source := Intent.Scripted.new()
var clock := 0
var blows: Array = []
var other_blows := {}
var places := {}
var jumps := 0


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, other: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return other


func _on_blow(blow: Dictionary) -> void:
	if float(blow.amount) <= 0.0 or float(blow.hull) > 5000.0:
		return
	var by := String(blow.source)
	if Roster.row(by).is_empty():
		other_blows[by] = int(other_blows.get(by, 0)) + 1
	else:
		blows.append([clock, by, float(blow.hull)])


func _steer(centre: Vector3, want: float) -> void:
	var ball: Vector3 = game.player.ball_position()
	var speed: float = game.player.planar_velocity().length()
	var out := Vector3(ball.x - centre.x, 0.0, ball.z - centre.z)
	if out.length() < 1.0:
		out = Vector3.RIGHT
	var way := (out.normalized().cross(Vector3.UP) + out.normalized() * clampf((CIRCLE_M - out.length()) / 12.0, -1.5, 1.5)).normalized()
	var frame: Basis = game.camera.yaw_basis()
	if want > 10.0 or speed < want:
		source.hold = {"move": Vector2(way.dot(frame.x), way.dot(-frame.z)).normalized()}
	else:
		source.hold = {"brake_held": true} if speed > want + 1.0 else {}


func _lost(centre: Vector3) -> bool:
	var ball: Vector3 = game.player.ball_position()
	return ball.y < game.ctx.terrain.height(ball.x, ball.z) - 5.0 or Vector2(ball.x - centre.x, ball.z - centre.z).length() > CIRCLE_M * 2.5


func _alive() -> Array:
	return get_nodes_in_group("enemy").filter(func(u) -> bool: return is_instance_valid(u) and not u.is_dead())


# A solid that jumps throws whatever it touches. A fast fall is no jump: each of its steps is like the one before.
func _watch_jumps() -> void:
	var ball: Vector3 = game.player.ball_position()
	for u in _alive():
		var id: int = u.get_instance_id()
		var at: Vector3 = u.global_position
		var solid: bool = u.get_collision_layer_value(3)
		var was: Array = places.get(id, [at, false, 0, Vector3.ZERO])
		var moved: Vector3 = at - was[0]
		places[id] = [at, solid, u.get("phase"), moved]
		if solid and moved.length() * HZ > 60.0 and (moved - was[3]).length() * HZ > 20.0 and at.distance_to(ball) < 40.0:
			jumps += 1
			print("J t=%.2f %s moved %s in one step, solid before %s, phase %s -> %s, tier %s, ball %.1f m off, over ground %.2f" % [float(clock) / HZ, u.get("kind"), moved,
				was[1], was[2], u.get("phase"), u.get("lod_tier"), at.distance_to(ball), at.y - game.ctx.terrain.height(at.x, at.z)])


# Who is first in the queue, by the queue's own order.
func _head() -> Node:
	var best: Node = null
	for u in get_nodes_in_group(Budget.WAITING):
		var since := int(u.get_meta(Budget.WAITING, 0)) - (int(best.get_meta(Budget.WAITING, 0)) if best != null else 0)
		if best == null or since < 0 or (since == 0 and u.get_instance_id() < best.get_instance_id()):
			best = u
	return best


func _cause() -> String:
	if not get_nodes_in_group(Budget.ATTACKING).is_empty():
		return "blow_under_way"
	if Book.pending() > 0:
		return "booked_not_begun"
	var ball: Vector3 = game.player.ball_position()
	if _alive().filter(func(u) -> bool: return u.global_position.distance_to(ball) < REACH_M).is_empty():
		return "nobody_near"
	return "queue_waits" if _head() != null else "nobody_asks"


func _row(cause: String) -> String:
	var ball: Vector3 = game.player.ball_position()
	var near := _alive().filter(func(u) -> bool: return u.global_position.distance_to(ball) < REACH_M).size()
	var head := _head()
	var first := "none"
	if head != null:
		first = "%s %.0f m tier %s waits %.1f s" % [head.get("kind"), head.global_position.distance_to(ball), head.get("lod_tier"),
			float(Engine.get_physics_frames() - int(head.get_meta(Budget.WAITING, 0))) / HZ]
	var doing := get_nodes_in_group(Budget.ATTACKING).map(func(u) -> String: return "%s %.0f m" % [u.get("kind"), u.global_position.distance_to(ball)])
	return "S t=%.0f %s first=[%s] doing=%s booked=%d near=%d" % [float(clock) / HZ, cause, first, doing, Book.pending(), near]


func _run() -> void:
	var stage := int(_arg("stage", "3"))
	var want := float(_arg("want", "0"))
	var seed_value := int(_arg("seed", "101"))
	var gather := int(_arg("gather", "180"))
	var secs := int(_arg("secs", "60"))
	var plant := _arg("plant", "")
	seed(7000 + seed_value)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.run.run_seed_override = seed_value
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	for i in 6000:
		if terrain.rows_ready(stage) and terrain.is_ready(stage) and game.flow.state_name() == "stage":
			break
		await process_frame
	if game.flow.state_name() != "stage":
		print("G stage=%d seed=%d NOT STARTED, state %s" % [stage, seed_value, game.flow.state_name()])
		quit(2)
		return
	game.presentation.juice.hit_stop_sink = func(_s: float): pass
	Engine.physics_ticks_per_second = HZ
	seed(9000 + seed_value)
	var at: Vector3 = terrain.spawn_point(stage)
	var centre := Vector3(at.x, 0.0, at.z)
	var spot: Vector3 = game.player.ball_position()
	var resets := 0
	for tick in gather * HZ:
		_steer(centre, 14.0)
		game.run.hp = game.run.max_hp
		if _lost(centre):
			game.player.reset_to(spot)
			resets += 1
		await physics_frame
	game.run.set_max_hp(999999.0)
	game.events.player_blow.connect(_on_blow)
	var held := 0
	var last := 0
	var causes := {}
	var speed_sum := 0.0
	var stuck: Node = null
	var idle := 0
	var idle_most := 0
	for tick in secs * HZ:
		clock = tick
		if want == 0.0:
			source.hold = {"brake_held": true}
		else:
			_steer(centre, want)
			if _lost(centre):
				game.player.reset_to(spot)
				resets += 1
		if plant == "stuck":
			if stuck == null or not is_instance_valid(stuck) or not stuck.is_in_group(Budget.WAITING):
				stuck = _head()
			if stuck != null:
				stuck.process_mode = Node.PROCESS_MODE_DISABLED
		await physics_frame
		game.run.hp = 999999.0
		_watch_jumps()
		idle = idle + 1 if get_nodes_in_group(Budget.ATTACKING).is_empty() else 0
		idle_most = maxi(idle_most, idle)
		held += int(paused or game.flow.state_name() != "stage")
		speed_sum += game.player.planar_velocity().length()
		if not blows.is_empty():
			last = blows[-1][0]
		if tick - last > ROWS_AFTER_S * HZ:
			var cause := _cause()
			causes[cause] = int(causes.get(cause, 0)) + 1
			if (tick - last) % HZ == 0:
				print(_row(cause))
	var gaps: Array = []
	var from := 0
	for t in blows.map(func(b: Array) -> int: return b[0]) + [clock]:
		gaps.append(snappedf(float(t - from) / HZ, 0.1))
		from = t
	for cause in causes:
		causes[cause] = snappedf(float(causes[cause]) / HZ, 0.1)
	var longest: float = gaps.max()
	print("G stage=%d want=%.0f seed=%d longest=%.1f %s idle=%.1f jumps=%d hits=%d hull=%.0f alive=%d speed=%.1f resets=%d held=%.1f silent_why=%s others=%s gaps=%s" % [stage, want, seed_value,
		longest, "GREEN" if longest <= LONGEST_S else "RED", float(idle_most) / HZ, jumps, blows.size(), blows.reduce(func(sum: float, b: Array) -> float: return sum + float(b[2]), 0.0), _alive().size(),
		speed_sum / float(secs * HZ), resets, float(held) / HZ, JSON.stringify(causes), JSON.stringify(other_blows), JSON.stringify(gaps)])
	quit(0 if longest <= LONGEST_S else 1)
