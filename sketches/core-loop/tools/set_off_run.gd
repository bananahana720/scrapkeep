extends SceneTree

# Plays the horde of "Set them off" by itself and prints what happened. Headless, or drawn with --write-movie.
#   --yard=sandbox --proto=<number>, and in the environment SET_OFF_S=30 SET_OFF_HZ=90 SET_OFF_OLD=1 (the rule is off)
# Pictures without a film: SET_OFF_DRAW=<folder> SET_OFF_FROM=<second>, and --fixed-fps says how many a second.
# The player waits for a wind-up, rams it and rolls on. It never steers a chain on purpose.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const LEAST_SPEED := 20.0
const NEAR_M := 30.0

var _game
var _yard
var _room
var _source := Intent.Scripted.new()
var _left := 30.0
var _clock := 0.0
var _killed := 0
var _blows_taken := 0
var _all_down := -1.0
var _losses: Array[String] = []
var _rule_us: Array[int] = []
var _drops := 0
var _was := Vector3.ZERO
var _seen := 0
var _timed := false
var _folder := ""
var _due := 0.0
var _pictures := 0
var _draws := false
var _chains: Array[String] = []


func _initialize() -> void:
	SimClock.ticks = true
	_left = float(_env("SET_OFF_S", "30"))
	Engine.physics_ticks_per_second = int(_env("SET_OFF_HZ", "90"))
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_folder = _env("SET_OFF_DRAW", "")
	_due = float(_env("SET_OFF_FROM", "0"))


func _process(_delta: float) -> bool:
	if _folder == "":
		return false
	var on := _clock >= _due and _clock > 0.0
	RenderingServer.render_loop_enabled = on
	if on and not _draws:
		_draws = true
		var wide := int(_env("SET_OFF_WIDE", "800"))
		root.size = Vector2i(wide, wide * 9 / 16)
		root.scaling_3d_scale = float(_env("SET_OFF_SCALE", "0.6"))
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.use_taa = false
		RenderingServer.frame_post_draw.connect(_keep)
	return false


func _keep() -> void:
	print("picture %d at %.2f" % [_pictures, _clock])
	root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [_folder, _pictures], 0.9)
	_pictures += 1


static func _env(key: String, other: String) -> String:
	var value := OS.get_environment(key)
	return value if value != "" else other


func _physics_process(delta: float) -> bool:
	if _yard == null:
		_yard = Yard.open(_game)
		if _yard != null:
			_game.player.source = _source
			_room = _game.get_node("SandboxRoom")
			_game.events.enemy_killed.connect(func(_k, _a, _s): _killed += 1)
			_game.events.player_hit.connect(func(amount, _s): _blows_taken += int(amount > 0.0))
		return false
	if _room.at < 0 or not _room.ready_to_play():
		return false
	if _clock == 0.0:
		if _env("SET_OFF_OLD", "") != "":
			_room.switch_off()
		else:
			_rule().set_physics_process(false)
			_rule().went_off.connect(func(kind, link): _chains.append("%.1f %s %d" % [_clock, kind, link]))
	_clock += delta
	if _clock > 0.4 and not _timed and _room.on:
		_timed = true
		_time_parts()
	if _room.on:
		var from := Time.get_ticks_usec()
		_rule().step(delta)
		_rule_us.append(Time.get_ticks_usec() - from)
		if _rule().chains > _seen:
			_seen = _rule().chains
			_losses.append("%.1f" % (_game.player.planar_velocity().length() - _was.length()))
	_was = _game.player.planar_velocity()
	_drive()
	if _all_down < 0.0 and _killed > 0 and _standing() == 0:
		_all_down = _clock
	if _clock > _left or _all_down > 0.0 and _clock > _all_down + 1.5:
		_finish()
		return true
	return false


func _rule():
	return _room.entry().rule


# What the longest possible drawing costs with this horde.
func _time_parts() -> void:
	var pool: Array[Node3D] = []
	pool.assign(_game.ctx.spawner.spatial_hash.all().filter(func(e): return is_instance_valid(e)))
	var from := Time.get_ticks_usec()
	var drawn: Array = []
	for i in 20:
		drawn = _rule().plan(pool[i % pool.size()], Vector3(0, 0, 1).rotated(Vector3.UP, i), 8, pool)
	print("plan of 8 among %d: %d us" % [pool.size(), (Time.get_ticks_usec() - from) / 20])


func _standing() -> int:
	return get_nodes_in_group("enemy").filter(func(e): return not e.is_queued_for_deletion() and not e.is_dead()).size()


func _drive() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var speed: float = _game.player.planar_velocity().length()
	var goal := Vector3.INF
	var least := INF
	for enemy in get_nodes_in_group("enemy"):
		if enemy.is_queued_for_deletion() or enemy.is_dead():
			continue
		var to: Vector3 = enemy.global_position - ball
		to.y = 0.0
		# A machine that winds up is worth a detour.
		var far := to.length() * (0.35 if enemy.winding_up() else 1.0)
		if far < least:
			least = far
			goal = to
	if goal == Vector3.INF:
		goal = Vector3(-ball.x, 0, -ball.z)
	# Rolls on past the pack before it turns round.
	var on: Vector3 = _game.player.planar_velocity()
	if goal.length() < 12.0 and on.length() > 6.0 and goal.dot(on) < 0.0:
		goal = on
	goal = goal.normalized()
	var basis: Basis = _game.camera.yaw_basis()
	_source.hold = {"move": Vector2(goal.dot(basis.x), goal.dot(-basis.z))}
	if speed < LEAST_SPEED:
		_source.press["shift_pressed"] = true


func _finish() -> void:
	_rule_us.sort()
	var n := _rule_us.size()
	var line := "set off %s %d Hz: %.0f s, beaten %d, standing %d, all down at %.1f, blows taken %d" % ["on" if _room.on else "OFF", Engine.physics_ticks_per_second, _clock, _killed, _standing(), _all_down, _blows_taken]
	if _room.on:
		line += ", chains %d, went off %d, longest %d, met %d, ball speed change at each %s, rule us: middle %d, mean %d, p99 %d, most %d" % [_rule().chains, _rule().blows, _rule().longest,
			_rule().met, _losses, _rule_us[n / 2], _rule_us.reduce(func(a, b): return a + b) / n, _rule_us[int(n * 0.99)], _rule_us[-1]]
	print(line)
	print("  ", "; ".join(_chains))
	quit(0)
