extends SceneTree

# The marching crowd in the real game on the yard, played by robots through the keys alone. One line a speed:
# godot --headless --fixed-fps 90 --path . --script res://tools/march_robot.gd -- --tune=patterns.system=3 --figure=0 --who=reads --passes=20 --speeds=16,30,45
#   straight  rolls on as it came, so its hits say that the figure is a danger at all
#   reads     steers by what dangers() says and by nothing else
#   backs     reads too, and takes the line that mows the most machines down from behind
#   leader    reads too, goes for the leader, and throws it on the beat
# "dodge" counts passes without a cut, "mown" the small machines that fell, "through" the seconds from the first post to the last.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const GameContext := preload("res://src/core/context.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const Danger := preload("res://src/combat/patterns/danger.gd")
const MarchHost := preload("res://src/combat/patterns/march/march_host.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const LANE_Z := -80.0
const FROM_X := -150.0
const WAY := Vector3.RIGHT
const SIDE := Vector3.BACK
# What the keys push a ball that rolls: movement.tres, drive_accel.
const PUSH := 24.0
const LOOK_S := 1.5
const LOOKS := 15
const PLAN_EVERY := 5
const TOUCH := 1.3

# Name, who steers, figure, speed, metres to the right of the middle, and how far past it the film ends.
const FILM := [
	["1-first-warning", "straight", Figures.FILES, 22.0, -5.0, -6.0],
	["2-clean-dodge", "reads", Figures.FILES, 30.0, 5.0, 6.0],
	["3-hit", "straight", Figures.FILES, 30.0, 6.0, 4.0],
	["4-ram", "leader", Figures.FILES, 30.0, -6.0, 26.0],
	["5-throw", "leader", Figures.COMBS, 30.0, 0.0, 30.0],
	["6-densest", "reads", Figures.RING, 30.0, 8.0, 10.0],
]


class YardGame extends Game:
	func _chosen_table() -> Variant:
		return YardTable


var _settings: Dictionary[String, String] = {"figure": "0", "who": "reads", "passes": "20", "speeds": "16,30,45", "beat": "0", "crowd": "led"}
var _game: YardGame
var _host: MarchHost
var _ctx: GameContext
var _player: PlayerBall
var _camera: ChaseCamera
var _run_state: RunState
var _field: Node3D
var _source := Intent.Scripted.new()
var _beat_at := 0.0
var _leader: Node3D
var _thrown := 0


func _initialize() -> void:
	SimClock.ticks = true
	for said in OS.get_cmdline_user_args():
		var pair := said.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2:
			_settings[pair[0]] = pair[1]
	if _settings.has("film"):
		RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _run() -> void:
	await _boot()
	if _settings.has("film"):
		await _film()
		quit()
		return
	for speed in _settings["speeds"].split_floats(","):
		var clean := 0
		var mown := 0
		var leaders := 0
		var slow := 0.0
		var said := ""
		var passes := int(_settings["passes"])
		for n: int in passes:
			var row: Dictionary = await _pass(n, speed)
			clean += int(row.cuts == 0)
			mown += row.mown
			leaders += row.leaders
			slow += row.kept
			said += "." if row.cuts == 0 else str(row.cuts)
		print("ROBOT %s %s at %.0f: dodge %d of %d, mown %.1f a pass, thrown %d, speed kept %.0f%% %s" % [_settings["who"],
			Figures.NAMES[_host.only], speed, clean, passes, float(mown) / passes, leaders, 100.0 * slow / passes, said])
	quit()


# The six moments, one after the other, for --write-movie. Each says in which frames it lies.
func _film() -> void:
	# This machine draws in software, so only what the film needs is drawn, and coarsely.
	_settings["wait"] = "0.4"
	_ctx.lines.call(&"hush", 600.0)
	_game.get_viewport().scaling_3d_scale = float(_settings.get("scale", "0.6"))
	_game.get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	for row: Array in FILM:
		if not _settings["film"] in ["all", row[0]]:
			continue
		_settings["who"] = row[1]
		_host.only = row[2]
		_settings["lane"] = str(row[4])
		_settings["past"] = str(row[5])
		var from := Engine.get_process_frames()
		var saw := await _pass(0, row[3])
		RenderingServer.render_loop_enabled = false
		print("FILM %s frames %d to %d: cuts %d, mown %d, thrown %d" % [row[0], from, Engine.get_process_frames(), saw.cuts, saw.mown, saw.leaders])


func _boot() -> void:
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard := Yard.hook(_game, "one_brute")
	while _pack_of(yard).is_empty():
		await physics_frame
	yard.set_physics_process(false)
	_ctx = _game.ctx
	_player = _ctx.player
	_camera = _ctx.camera
	_run_state = _ctx.run
	_player.source = _source
	_run_state.set_max_hp(99999.0)
	_host = _game.find_child("MarchHost", true, false)
	_field = _game.find_child("PatternField", true, false)
	if _host == null:
		push_error("march_robot: start it with --tune=patterns.system=3")
		quit(2)
		return
	var _told: int = _ctx.events.machine_thrown.connect(func(_who: Node3D, _from: Vector3, _way: Vector3, _beat: bool) -> void: _thrown += 1)
	_host.only = int(_settings["figure"])
	_field.set_physics_process(false)
	_ctx.calm = true
	if float(_settings["beat"]) > 0.0:
		MusicBeat.heard = func() -> Vector2: return Vector2(fposmod(_beat_at, float(_settings["beat"])), float(_settings["beat"]))


func _pass(n: int, speed: float) -> Dictionary:
	_source.hold = {}
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_host.crowd.clear()
	for i: int in 3:
		await physics_frame
	_run_state.hp = 99999.0
	var crowd := _host.crowd
	var lane: float = (fposmod(n * 0.618034, 1.0) - 0.5) * 30.0
	if _settings.has("lane"):
		lane = float(_settings["lane"])
	# Each pass comes upon the figure on another beat.
	var beat := fposmod(n * 0.371, 1.0)
	var ahead := 28.0 + speed * 1.7
	_source.hold = {}
	_player.reset_to(_drop(FROM_X, LANE_Z + lane, 1.05))
	var middle: Vector3 = _drop(FROM_X + ahead, LANE_Z, 0.0)
	_field.set_physics_process(_settings["crowd"] in ["led", "alone"])
	# "none" rolls over the same ground without a figure, "alone" meets a figure that nobody leads.
	# "today" meets the same heavy machine with no figure round it.
	_leader = null if _settings["crowd"] in ["none", "alone"] else _host.call(&"_send_leader", middle)
	if _settings["crowd"] in ["led", "alone"]:
		_host.call(&"_muster", middle, WAY, _leader)
	for i: int in int((float(_settings["wait"]) if _settings.has("wait") else 2.0 + beat * 3.8) * Engine.physics_ticks_per_second):
		await physics_frame
		_beat_at += 1.0 / Engine.physics_ticks_per_second
	_player.reset_to(_drop(FROM_X, LANE_Z + lane, 1.05), WAY * speed)
	_camera.snap(WAY)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var threw := _thrown
	var hz := Engine.physics_ticks_per_second
	var kept := 1.0
	var cuts := 0
	var mown := 0
	for i: int in int(12.0 * hz):
		await physics_frame
		_beat_at += 1.0 / hz
		if _settings["who"] == "leader" and _thrown == threw and _rings() and crowd.clock.near_beat():
			_source.press = {"fire_pressed": true}
		cuts = maxi(cuts, crowd.cuts)
		mown = maxi(mown, crowd.fallen)
		var ball: Vector3 = _player.ball_position()
		if (ball - middle).dot(WAY) > float(_settings.get("past", "32")):
			kept = _player.state.velocity.length() / speed
			break
		if _settings.has("film"):
			# From so far before the figure.
			RenderingServer.render_loop_enabled = (ball - middle).dot(WAY) > -float(_settings.get("before", "50"))
		if i % PLAN_EVERY == 0:
			_steer(ball, _player.state.velocity)
	_field.set_physics_process(false)
	return {"cuts": cuts, "mown": mown, "leaders": _thrown - threw, "kept": kept}


func _drop(x: float, z: float, lift: float) -> Vector3:
	return _ctx.terrain.call(&"drop_point", x, z, lift)


func _pack_of(yard: Node) -> Array:
	return yard.get(&"pack")


func _rings() -> bool:
	var throws: Object = _ctx.spawner.get(&"machine_throw")
	return throws.get(&"ringing") != null


# Looks at seven ways to push the keys and takes the one that meets no edge, and among those the one it likes best.
func _steer(ball: Vector3, speed: Vector3) -> void:
	var who := _settings["who"]
	if who == "straight":
		return
	var edges := _host.dangers(LOOK_S)
	var best := INF
	var pick := Vector2.ZERO
	for push: Vector2 in [Vector2.ZERO, Vector2(-1, 0.2), Vector2(1, 0.2), Vector2(-1, 0.5), Vector2(1, 0.5), Vector2(-1, 1.5), Vector2(1, 1.5)]:
		var cost := _meets(edges, ball, speed, push) + push.y * absf(push.x) * 0.05 + _wish(who, ball, speed, push)
		if cost < best:
			best = cost
			pick = push
	_source.hold = {"move": Vector2(pick.x, 1.0).normalized()}


func _along(ball: Vector3, speed: Vector3, push: Vector2, at: float) -> Vector3:
	var pushed := minf(at, push.y)
	var gain := push.x * PUSH * pushed
	return ball + speed * at + SIDE * (gain * pushed * 0.5 + gain * maxf(0.0, at - pushed))


func _meets(edges: Array[Danger], ball: Vector3, speed: Vector3, push: Vector2) -> float:
	var worst := 0.0
	for n: int in range(1, LOOKS + 1):
		var at := LOOK_S * n / LOOKS
		var spot := _along(ball, speed, push, at)
		var going := speed + SIDE * push.x * PUSH * minf(at, push.y)
		for edge in edges:
			if at < edge.live_from - 0.06 or at > edge.live_until + 0.06:
				continue
			var a := edge.a + edge.velocity * at
			var b := edge.b + edge.velocity * at
			var near := Geometry3D.get_closest_point_to_segment(Vector3(spot.x, a.y, spot.z), a, b)
			# Between two looks a fast ball goes some way.
			if Vector2(near.x - spot.x, near.z - spot.z).length() < TOUCH + going.length() * LOOK_S / LOOKS * 0.5:
				worst = maxf(worst, 10.0 * (1.2 - at / LOOK_S))
	return worst


func _wish(who: String, ball: Vector3, speed: Vector3, push: Vector2) -> float:
	var ends := _along(ball, speed, push, LOOK_S)
	var middle := _host.crowd.middle()
	if who == "leader":
		var goal := _leader.global_position if is_instance_valid(_leader) else middle
		var when := maxf(0.05, (goal - ball).dot(WAY) / maxf(speed.length(), 1.0))
		if (goal - ball).dot(WAY) < 0.0:
			return 0.0
		return absf((_along(ball, speed, push, minf(when, LOOK_S)) - goal).dot(SIDE)) * 0.3
	# Not out of the lane for nothing.
	return maxf(0.0, absf((ends - middle).dot(SIDE)) - 22.0) * 0.1
