extends SceneTree

# Rams one enemy at rest, winding up and attacking, at three speeds, and prints the ball's speed before and after.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/ram_table.gd -- --yard=one_chaser

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const SPEEDS := [14.0, 20.0, 30.0]
const OFFSETS := [0.0, 0.5, 1.0]
# How the enemy stands when it is hit. "" is one that does not think at all, "none" is the same roll with nobody there.
# "lunge, no blow" is the same attack with nobody listening to its hit: what is left is the body alone.
const STATES := ["none", "", "windup", "lunge", "lunge, no blow"]
const NAMES := {"none": "nobody there", "": "at rest", "windup": "winding up", "lunge": "attacking", "lunge, no blow": "attacking, blow switched off"}
const LEAD_S := 0.2
const BAIT_M := 7.0
const RADII := 1.9

var _game
var _yard
var _struck := []
var _hurt := 0.0
var _first := ""
var _kind := "chaser"
var _drive := false


func _initialize() -> void:
	SimClock.ticks = true
	_drive = "--drive" in OS.get_cmdline_user_args()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _yard == null:
		await physics_frame
		_yard = Yard.open(_game)
	while _yard.pack.is_empty():
		await physics_frame
	_kind = String(_yard.row["kinds"][0])
	_game.player.source = Intent.Scripted.new()
	_game.player.struck.connect(func(_e, kind, force):
		_struck.append("%s %.0f" % [kind, force])
		_touch("ball"))
	_game.events.player_hit.connect(func(amount, _source):
		_hurt += amount
		_touch("enemy"))
	print("ram | %s | %d Hz | keys %s" % [_kind, Engine.physics_ticks_per_second, "forward held" if _drive else "none"])
	print("ram | state | offset m | before | lowest in 0.1 s | highest in 0.1 s | after 0.1 s | after 0.5 s | up | turned deg | touched first | it was | hit as | enemy speed after | enemy hp | ball hurt | forward speed, tick by tick")
	var only := OS.get_cmdline_user_args().filter(func(arg): return arg.begins_with("--only="))
	for state in STATES if only.is_empty() else [only[0].trim_prefix("--only=")]:
		for speed in SPEEDS:
			for offset in OFFSETS:
				if state == "none" and offset > 0.0:
					continue
				await _case(state, speed, offset)
	quit(0)


func _touch(who: String) -> void:
	if _first.is_empty():
		_first = who


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_yard.pack.clear()
	for i in 20:
		await physics_frame


func _case(state: String, speed: float, offset: float) -> void:
	var player = _game.player
	player.source.hold = {}
	await _clear()
	_game.presentation.juice.reset_stops()
	var mid: Vector2 = YardMap.MIDDLE
	var at: Vector3 = _game.ctx.terrain.drop_point(mid.x, mid.y, 1.6)
	var enemy: Node3D = null
	player.reset_to(_game.ctx.terrain.drop_point(mid.x, mid.y + BAIT_M, 1.2))
	if state != "none":
		enemy = _game.combat.spawn_enemy(_kind, at)
		if state == "":
			enemy.live = func(): return false
		for i in (60 if state == "" else 2):
			await physics_frame
		if state != "":
			var wanted := state.get_slice(",", 0)
			var left := 900
			while left > 0 and (not is_instance_valid(enemy) or enemy.state_name() != wanted):
				left -= 1
				await physics_frame
			if left == 0:
				print("ram | %s | %.1f | never got there" % [NAMES[state], offset])
				return
		at = enemy.global_position
		if state.ends_with("no blow"):
			for link in enemy.hit_player.get_connections():
				enemy.hit_player.disconnect(link["callable"])
	# Straight at it along the line it faces, so an attacker is met head on.
	var ball: Vector3 = player.ball_position()
	var line := Vector3(at.x - ball.x, 0.0, at.z - ball.z).normalized()
	var closing := speed + (32.0 if state.begins_with("lunge") else 0.0)
	var from := at - line * (RADII + closing * (0.09 if state.begins_with("lunge") else LEAD_S)) + line.cross(Vector3.UP) * offset
	from.y = _game.ctx.terrain.drop_point(from.x, from.z, 1.0).y
	_struck.clear()
	_hurt = 0.0
	_first = ""
	player.reset_to(from, line * speed)
	if _drive:
		var basis: Basis = _game.camera.yaw_basis()
		player.source.hold = {"move": Vector2(line.dot(basis.x), line.dot(-basis.z))}
	var before := speed
	var met := false
	var was_doing := ""
	for i in 60:
		var was: float = player.planar_velocity().length()
		if is_instance_valid(enemy):
			was_doing = enemy.state_name()
		await physics_frame
		if not _struck.is_empty() or (state == "none" and i == 18):
			before = was
			met = true
			break
	if not met:
		print("ram | %s | %.1f | %.0f | no contact" % [NAMES[state], offset, speed])
		return
	var hz := Engine.physics_ticks_per_second
	var lowest := 999.0
	var highest := 0.0
	var trace: Array = []
	var soon := 0.0
	var up := 0.0
	var turned := 0.0
	var pushed := 0.0
	for i in hz / 2:
		var v: Vector3 = player.planar_velocity()
		if i < 6:
			trace.append("%.0f" % v.dot(line))
		if i < hz / 10:
			lowest = minf(lowest, v.length())
			highest = maxf(highest, v.length())
			up = maxf(up, player.state.velocity.y)
		if i == hz / 10:
			soon = v.length()
			turned = rad_to_deg(line.angle_to(v)) if v.length() > 0.1 else 0.0
		if is_instance_valid(enemy):
			pushed = maxf(pushed, enemy.velocity.length())
		await physics_frame
	var hp := "-" if state == "none" else ("%.0f" % enemy.hp if is_instance_valid(enemy) and not enemy.is_dead() else "beaten")
	print("ram | %s | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %.0f | %s | %s | %s | %.0f | %s | %.0f | %s" % [NAMES[state], offset, before,
		lowest, highest, soon, player.planar_velocity().length(), up, turned, _first, was_doing, ", ".join(_struck), pushed, hp, _hurt, " ".join(trace)])
