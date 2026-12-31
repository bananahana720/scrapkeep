extends SceneTree

@warning_ignore_start("return_value_discarded", "unsafe_method_access")

# A computer player among the first park's own crowds, headless, to see what setting machines off is worth.
#   -- --trials=12 [--only="wind-up, late"] --rule=on|off: one hit each into the same crowds, to see what speed, timing and side are worth
#      [--draw=<folder> --from=<n>] draws try n and stops
#   -- --hand=roller|timer --rule=on|off --seconds=60 --seed=1 --packs=3 --hz=90 [--draw=<folder> --from=<second>]
# Drawn it keeps every picture; --fixed-fps says how many a second.
# roller: rams whoever is nearest, a wind-up a little sooner. timer: goes for the wind-up from which most would go off, and
# comes late in it. Both keep clear of nothing, so blows taken are the price.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const SetOff := preload("res://src/combat/set_off.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")

const PLACE := Vector2(18.0, 112.0)
const LEAST_SPEED := 18.0
const FAR_M := 45.0

var _game: Game
var _rule: SetOff
var _source := Intent.Scripted.new()
var _args := {}
var _dice := RandomNumberGenerator.new()
var _on := true
var _timer := false
var _clock := 0.0
var _beaten := 0
var _blows := 0
var _waves := 0
var _cleared: Array[float] = []
var _since := 0.0
var _folder := ""
var _pictures := 0
var _by_size := {}
var _hits_at: Array[float] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		_args[pair[0]] = pair[1] if pair.size() > 1 else "1"
	SimClock.ticks = true
	_on = _args.get("rule", "on") == "on"
	_timer = _args.get("hand", "roller") == "timer"
	_folder = _args.get("draw", "")
	_dice.seed = int(_args.get("seed", "1"))
	Engine.physics_ticks_per_second = int(_args.get("hz", "90"))
	# Nothing is drawn until the pictures begin: a park drawn by the processor alone fills the memory while it is built.
	if _folder != "":
		root.msaa_3d = Viewport.MSAA_DISABLED
		RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 60:
		await physics_frame
	_game.world.process_mode = Node.PROCESS_MODE_DISABLED
	_rule = _game.combat.get_node("SetOff")
	if not _on:
		_rule.free()
	else:
		_rule.was_met.connect(func(_e: Node3D, _l: int) -> void: _hits_at.append(_clock))
		_rule.went_off.connect(func(_kind: String, link: int) -> void: _by_size[link + 1] = int(_by_size.get(link + 1, 0)) + 1; if link == 0: _tell(_kind))
	_game.events.enemy_killed.connect(func(_k: String, _a: Vector3, _s: int) -> void: _beaten += 1)
	_game.events.player_hit.connect(func(amount: float, _s: Variant) -> void: _blows += int(amount > 0.0))
	_game.player.reset_to(_game.ctx.terrain.drop_point(PLACE.x, PLACE.y, 1.05))
	var hz := Engine.physics_ticks_per_second
	if _args.has("trials"):
		await _trials(int(_args["trials"]))
		quit(0)
		return
	var long := int(float(_args.get("seconds", "60")) * hz)
	_wave()
	if _folder != "":
		RenderingServer.frame_post_draw.connect(_keep)
	for i in long:
		await physics_frame
		_clock = float(i) / hz
		_game.run.hp = _game.run.max_hp
		if _folder != "" and not RenderingServer.render_loop_enabled and _clock >= float(_args.get("from", "0")):
			_begin_pictures()
		if _standing().is_empty():
			_cleared.append(_clock - _since)
			_wave()
		_drive()
	_cleared.sort()
	print("RESULT hand %s rule %s seed %s: beaten %d in %.0f s, blows taken %d, crowds cleared %d, middle time %.1f s; chains %d, longest %d, met %d, by place in the chain %s" % [
		"timer" if _timer else "roller", "on" if _on else "off", _args.get("seed", "1"), _beaten, _clock, _blows, _cleared.size(),
		_cleared[_cleared.size() >> 1] if not _cleared.is_empty() else -1.0,
		_rule.chains if _on else 0, _rule.longest if _on else 0, _rule.met if _on else 0, _by_size])
	quit(0)


# One hit each into the same loose crowds, so that runs can be compared: how many machines are down 4 s later, by how the hit
# was timed and from which side it came.
func _trials(count: int) -> void:
	var rows := {}
	for how: String in ["slow, no wind-up", "fast, no wind-up", "wind-up, early", "wind-up, late", "wind-up, late, best side"]:
		if _args.get("only", how) != how:
			continue
		var downs: Array[int] = []
		for n in count:
			downs.append(await _trial(n, how))
		var sum := 0
		for one in downs:
			sum += one
		rows[how] = float(sum) / count
		print("TRIAL %-26s %.1f of 9 down on average, %s; chains %s, met %s, wind-up at the hit %s" % [how, rows[how], downs, _chains_by, _met_by, _wound_by])
		_wound_by.clear()
		_chains_by.clear()
		_met_by.clear()


var _chains_by: Array[int] = []
var _met_by: Array[int] = []
var _wound_by: Array[float] = []


func _trial(n: int, how: String) -> int:
	_dice.seed = 100 + n
	for enemy: Variant in _standing():
		enemy.queue_free()
	_source.hold = {}
	var middle: Vector3 = _game.ctx.terrain.drop_point(PLACE.x, PLACE.y, 1.6)
	_game.player.reset_to(middle + Vector3(0, 0, -45))
	await _frames(4)
	var draws := _folder != "" and n >= int(_args.get("from", "0"))
	var pool: Array[EnemyBase] = []
	for i in 9:
		var out := Vector3(0, 0, _dice.randf_range(3.0, 13.0)).rotated(Vector3.UP, _dice.randf() * TAU) if i > 0 else Vector3.ZERO
		var kind: String = ["chaser", "chaser", "lobber", "chaser", "plated_brute", "chaser", "hooker", "chaser", "chaser"][i]
		pool.append(_game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(middle.x + out.x, middle.z + out.z, 1.6)))
	await _frames(20)
	var first := pool[0]
	var way := Vector3(0, 0, 1).rotated(Vector3.UP, _dice.randf() * TAU)
	if how.ends_with("best side") and is_instance_valid(_rule):
		var most := -1
		for i in 12:
			var turned := Vector3(0, 0, 1).rotated(Vector3.UP, TAU * i / 12.0)
			var met := 0
			for one: SetOff.Blow in _rule.plan(first, turned, 8, pool, true):
				met += one.hits.size()
			if met > most:
				most = met
				way = turned
	var speed := 14.0 if how.begins_with("slow") or how.begins_with("wind-up") else 20.0
	if how.begins_with("wind-up"):
		first.call("begin_lunge", -way)
		# The ball needs about 0.2 s to get there.
		var due := (0.12 if draws else 0.5) if how.contains("late") else 0.0
		for i in 200:
			if SetOff.wound(first) >= due or SetOff.wound(first) < 0.0:
				break
			await _frames(1)
	var at := first.global_position
	# For a picture it comes from farther off, so that one can see it come.
	var off := 11.0 if draws else 4.5
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x - way.x * off, at.z - way.z * off, 1.05), way * speed)
	if draws:
		_game.camera.yaw = atan2(-way.x, -way.z)
		_begin_pictures()
		RenderingServer.frame_post_draw.connect(_keep)
		await _frames(int(3.2 * Engine.physics_ticks_per_second))
		print("chains %d, met %d" % ([_rule.chains, _rule.met] if is_instance_valid(_rule) else [0, 0]))
		quit(0)
		return 0
	var before := Vector2i(_rule.chains, _rule.met) if is_instance_valid(_rule) else Vector2i.ZERO
	var wound := -1.0
	for i in int(0.6 * Engine.physics_ticks_per_second):
		if is_instance_valid(_rule) and _rule.chains == before.x and is_instance_valid(first) and not first.is_dead():
			wound = SetOff.wound(first)
		await _frames(1)
	_wound_by.append(snappedf(wound, 0.01))
	# The ball is out of it now: what falls from here on fell by the chain.
	_game.player.reset_to(middle + Vector3(0, 0, -45))
	await _frames(int(3.4 * Engine.physics_ticks_per_second))
	if is_instance_valid(_rule):
		_met_by.append(_rule.met - before.y)
		_chains_by.append(_rule.chains - before.x)
	return pool.filter(func(e: Variant) -> bool: return not is_instance_valid(e) or e.is_dead()).size()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		_game.run.hp = _game.run.max_hp


# Where everybody stands round the chain that begins, for one who wants to know why it stays short.
func _tell(kind: String) -> void:
	var ball: Vector3 = _game.player.ball_position()
	print("chain at %.1f s, %s, ball %.0f m/s: machines at %s" % [_clock, kind, _game.player.planar_velocity().length(),
		_standing().map(func(e: Node3D) -> Vector2i: return Vector2i(roundi(e.global_position.x - ball.x), roundi(e.global_position.z - ball.z)))])


func _wave() -> void:
	AttackBudget.end_peace()
	_waves += 1
	_since = _clock
	var ball: Vector3 = _game.player.ball_position()
	var packs: Array = AlphaDefs.of(1)["packs"]
	for n in int(_args.get("packs", "3")):
		var pack: Dictionary = packs[_dice.randi() % packs.size()]
		var way := Vector3.FORWARD.rotated(Vector3.UP, _dice.randf() * TAU)
		for kind: String in pack["kinds"]:
			var at := Vector3(PLACE.x, 0.0, PLACE.y) + way * 14.0 + Vector3(_dice.randf_range(-6, 6), 0, _dice.randf_range(-6, 6))
			if Vector2(at.x - ball.x, at.z - ball.z).length() > 6.0:
				_game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z, 1.6))


func _standing() -> Array:
	return get_nodes_in_group("enemy").filter(func(e: Variant) -> bool: return e is EnemyBase and not e.is_queued_for_deletion() and not e.is_dead() \
		and Vector2(e.global_position.x - PLACE.x, e.global_position.z - PLACE.y).length() < 80.0 and not e.kind in ["warden", "vault"])


func _drive() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var flow: Vector3 = _game.player.planar_velocity()
	var speed := flow.length()
	var goal := Vector3.INF
	var best := -INF
	var pool: Array[EnemyBase] = []
	pool.assign(_standing())
	for enemy in pool:
		var to: Vector3 = (enemy.global_position - ball).slide(Vector3.UP)
		var far := to.length()
		var worth := -far
		var wound := SetOff.wound(enemy)
		if _timer:
			worth = _worth(enemy, to, far, speed, wound, pool)
		elif wound >= 0.0:
			worth = -far * 0.35
		if worth > best:
			best = worth
			goal = to
	# It rolls out past the crowd before it turns round, and never leaves the level place.
	var home := Vector3(PLACE.x - ball.x, 0.0, PLACE.y - ball.z)
	if home.length() > FAR_M or goal == Vector3.INF:
		goal = home
	elif goal.length() < 12.0 and speed > 6.0 and goal.dot(flow) < 0.0:
		goal = flow
	goal = goal.normalized()
	# The camera follows the way of the ball, as a player's would.
	if _folder != "" and speed > 4.0:
		_game.camera.yaw = lerp_angle(_game.camera.yaw, atan2(-flow.x, -flow.z), 0.05)
	var turn: Basis = _game.camera.yaw_basis()
	_source.hold = {"move": Vector2(goal.dot(turn.x), goal.dot(-turn.z))}
	if speed < LEAST_SPEED:
		_source.press["shift_pressed"] = true


# How many it would meet, seen from here, for the time it takes to get there.
func _worth(enemy: EnemyBase, to: Vector3, far: float, speed: float, wound: float, pool: Array[EnemyBase]) -> float:
	var eta := far / maxf(speed, 10.0)
	var then := wound + eta / 1.0
	var links := SetOff.links_for(minf(then, 1.0)) if wound >= 0.0 and then < 1.05 else SetOff.links_for(-1.0, _game.player.speed_tier())
	if links == 0:
		return -far
	var met := links
	if is_instance_valid(_rule):
		met = 0
		for one: SetOff.Blow in _rule.plan(enemy, SetOff.knocked_way(enemy.global_position - to.normalized() * 2.0, to, enemy.global_position), links, pool, wound >= 0.0 and SetOff.late(then)):
			met += one.hits.size()
	return 10.0 * met / (0.5 + eta)


func _begin_pictures() -> void:
	GraphicsPreset.apply("low")
	root.size = Vector2i(640, 360)
	for light: Light3D in root.find_children("*", "Light3D", true, false):
		light.shadow_enabled = false
	_game.camera.cam.far = 130.0
	RenderingServer.render_loop_enabled = true


func _keep() -> void:
	print("picture %d at %.2f s, %d ms, %d things in %d calls" % [_pictures, _clock, Time.get_ticks_msec(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [_folder, _pictures], 0.9)
	_pictures += 1
