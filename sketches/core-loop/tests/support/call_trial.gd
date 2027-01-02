extends SceneTree
# quirk: A robot hand in the real game, for the trials of travelling danger. It rolls at the machines, steers by the trial's
# own dangers() and throws on the beat, or with --hand=dodge only stays clear. Prints one line per event and a tally.
#   godot --headless --fixed-fps 60 --path . -s tests/support/call_trial.gd -- --table=park --tune=patterns.system=1 \
#     --scene=yard|park|boss --hand=ram|dodge --speed=30 --seconds=60 [--film=<folder> --from=5 --to=25 --every=4]
#     [--seed=<turns where the yard's machines stand>] [--boost=mid: a boost after each row]
#     Pictures need a drawing start: xvfb-run and --rendering-driver opengl3 in the place of --headless.
# Needs its own save folder, as every start of the engine does.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const Reader := preload("res://tests/support/pattern_reader.gd")
const ReadyGame := preload("res://tests/support/ready_game.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Yard := preload("res://src/dev/yard.gd")
const CallSystem := preload("res://src/combat/patterns/call/system.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Combat := preload("res://src/combat/combat.gd")
const Context := preload("res://src/core/context.gd")
const Director := preload("res://src/world/director.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PatternField := preload("res://src/combat/patterns/pattern_field.gd")
const RunState := preload("res://src/core/run_state.gd")
const Phrase := preload("res://src/combat/patterns/call/phrase.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const YardTable := preload("res://src/dev/yard_table.gd")

const SONG_BEAT_S := 0.46875
const YARD_MIDDLE := Vector3(-60.0, 0.0, -70.0)
const PACK := 5


class YardGame extends Game:
	func _chosen_table() -> GDScript:
		return YardTable


var game: Game
var field: PatternField
var player: PlayerBall
var combat: Combat
var camera: ChaseCamera
var clock := 0.0
var killed := 0
var hurt := 0.0
var hits := {}
var thrown := [0, 0]
var rammed := 0
var _rammed_at := -9.0
var _said := {}


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _word(flag: String, usual: String) -> String:
	return ReadyGame.words("--%s=" % flag, usual)[0]


func _say(what: String) -> void:
	print("EVENT %.2f %s" % [clock, what])


func _open(scene: String) -> Intent.Scripted:
	if scene == "yard":
		game = YardGame.new()
		game.test_mode = true
		root.add_child(game)
		while game.flow == null or game.camera == null or game.presentation == null:
			await physics_frame
		var yard: Yard = Yard.hook(game, _word("row", "run_down"))
		while yard.pack.is_empty():
			await physics_frame
		yard.set_physics_process(false)
		var source := Intent.Scripted.new()
		player = game.player
		player.source = source
		return source
	var ready := ReadyGame.new(self)
	await ready.boot(true)
	game = ready.game
	ready.start_run()
	await ready.enter(1)
	if scene == "boss":
		var flow: Flow = game.flow
		flow.enter_boss(Vector3.ZERO)
		var arrives := Engine.get_physics_frames() + 400
		while Engine.get_physics_frames() < arrives:
			await physics_frame
	return ready.source


func _run() -> void:
	var scene := _word("scene", "yard")
	var hand := _word("hand", "ram")
	var speed := float(_word("speed", "30"))
	var lasts := float(_word("seconds", "60"))
	var film := _word("film", "none")
	var from := float(_word("from", "0"))
	var to := float(_word("to", "0"))
	var every := int(_word("every", "4"))
	var turn := float(_word("seed", "0"))
	var mid_boost := _word("boost", "no") == "mid"
	if film != "none":
		RenderingServer.render_loop_enabled = false
	# Without a speaker no song keeps time. This beat has the tempo of the first park's.
	MusicBeat.heard = func() -> Vector2: return Vector2(fposmod(clock, SONG_BEAT_S), SONG_BEAT_S)
	var source: Intent.Scripted = await _open(scene)
	MusicBeat.heard = func() -> Vector2: return Vector2(fposmod(clock, SONG_BEAT_S), SONG_BEAT_S)
	player = game.player
	combat = game.combat
	camera = game.camera
	field = combat.get_node_or_null("PatternField")
	if field != null:
		field.system.clear()
	var run: RunState = game.run
	run.set_max_hp(99999.0)
	run.hp = 99999.0
	_listen()
	if film != "none":
		# Drawn by the processor: less of everything that is not the trial.
		for light in root.find_children("*", "Light3D", true, false):
			light.set("shadow_enabled", false)
	var context: Context = game.ctx
	var terrain: RefCounted = context.terrain
	var world := context.root.get_node_or_null("World")
	var director: Director = world.get("director") if world != null else null
	var reader := Reader.new()
	var dt := 1.0 / Engine.physics_ticks_per_second
	var next_pack := 0.0
	var boosted := -9.0
	var ringing := 0.0
	var faced := 0.0
	var tick := 0
	var shot := 0
	var longest := 0
	while clock < lasts:
		clock += dt
		tick += 1
		var at: Vector3 = player.ball_position()
		var foes := get_nodes_in_group("enemy").filter(func(one: Node3D) -> bool: return not one.has_method("is_dead") or not one.call("is_dead"))
		if scene == "yard" and foes.size() < PACK and clock > next_pack:
			next_pack = clock + 1.0
			var angle := clock * 2.4 + turn
			var land: Vector3 = terrain.call("drop_point", YARD_MIDDLE.x + sin(angle) * 45.0, YARD_MIDDLE.z + cos(angle) * 45.0, 2.0)
			var _one := combat.spawn_enemy(["chaser", "lobber"][int(clock) % 2], land)
		if scene == "park" and tick == roundi(20.0 / dt):
			_say("horde called %s" % [director.call_horde(Vector2(at.x, at.z))])
		var system: CallSystem = field.system as CallSystem if field != null else null
		var goal := _goal(hand, scene, at, foes, system)
		var way := (goal - at).slide(Vector3.UP).normalized()
		if way.length() < 0.5:
			way = Vector3.FORWARD
		# While rows come it squares up to them and steers to the side, as a hand does, unless who plays is near enough to ram.
		if system != null and (hand == "dodge" or goal.distance_to(at) > speed * 0.5):
			for bar: Phrase.Bar in system.rows.bars:
				if bar.kind == "row" and not bar.mine and system.rows.clock < bar.meet_s:
					way = Vector3(bar.way.x, 0.0, bar.way.y)
					break
		camera.yaw = lerp_angle(camera.yaw, atan2(-way.x, -way.z), 0.12)
		# It remembers where it is going as metres to the right, and that means another place once it has turned.
		if absf(angle_difference(camera.yaw, faced)) > 0.05:
			faced = camera.yaw
			reader = Reader.new()
		way = Vector3.FORWARD.rotated(Vector3.UP, camera.yaw)
		var move := Vector2(0.0, 1.0)
		if system != null and not system.dangers(2.0).is_empty():
			move.x = reader.steer(clock, at, player.state.velocity, way, system.dangers)
		else:
			reader = Reader.new()
		source.hold = {"move": move}
		if clock - boosted > 1.5 and player.planar_velocity().length() < speed:
			boosted = clock
			source.press = {"boost_pressed": true}
		if mid_boost and system != null and boosted < clock - 0.5 and system.rows.bars.any(func(bar: Phrase.Bar) -> bool: return not bar.mine and absf(system.rows.clock - bar.meet_s) < 0.1):
			boosted = clock
			source.press = {"boost_pressed": true}
			_say("boost in the phrase")
		ringing = ringing + dt if combat.machine_throw.ringing != null else 0.0
		if ringing > 0.2 and MusicBeat.on_time():
			source.press = {"fire_pressed": true}
		if system != null:
			_watch(system)
			longest = maxi(longest, system.rows.bars.size())
		var shown := film != "none" and clock >= from and clock < to and tick % every == 0
		if film != "none":
			# Needs --fixed-fps, and no GPU particles on the trial.
			RenderingServer.render_loop_enabled = shown or (clock >= from - 0.03 and clock < from)
		await physics_frame
		if film != "none":
			if GraphicsPreset.current != "low":
				var _low := GraphicsPreset.apply("low")
			root.scaling_3d_scale = 0.5
			root.msaa_3d = Viewport.MSAA_DISABLED
		if shown:
			await RenderingServer.frame_post_draw
			var _saved := root.get_texture().get_image().save_png("%s/%05d.png" % [film, shot])
			print("SHOT %d %.3f" % [shot, clock])
			shot += 1
	_tell(scene, hand, longest)
	quit()


func _goal(hand: String, scene: String, at: Vector3, foes: Array[Node], system: CallSystem) -> Vector3:
	if hand == "dodge" and scene == "yard":
		return YARD_MIDDLE + Vector3(sin(clock * 0.5), 0.0, cos(clock * 0.5)) * 70.0
	var best := INF
	var goal := at + Vector3.FORWARD.rotated(Vector3.UP, camera.yaw + (0.15 if scene != "yard" else 0.0)) * 40.0
	if hand == "dodge":
		return goal
	# Who plays is the one to ram.
	if system != null and system.caller() != null:
		return system.caller().global_position
	for one: Node3D in foes:
		var far := (one.global_position - at).slide(Vector3.UP).length()
		if far < best and far < 300.0 and one.get("kind") != "warden":
			best = far
			goal = one.global_position
	return goal


func _listen() -> void:
	var events: GameEvents = game.events
	var _a := events.player_hit.connect(func(amount: float, source: String) -> void:
		hurt += amount
		hits[source] = int(hits.get(source, 0)) + 1
		_say("hit by %s, %.0f, %.2f s after a ram" % [source, amount, clock - _rammed_at]))
	var _b := events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int) -> void:
		killed += 1
		_say("beaten %s" % kind))
	var _c := events.machine_thrown.connect(func(_one: Node3D, _from: Vector3, _way: Vector3, on_beat: bool) -> void:
		thrown[int(on_beat)] += 1
		_say("thrown, on the beat %s" % on_beat))
	var _d := events.enemy_struck.connect(func(_one: Node3D, kind: String, _force: float) -> void:
		if kind == "ram":
			rammed += 1
			_rammed_at = clock)


func _watch(system: CallSystem) -> void:
	for key: String in system.tally:
		if int(system.tally[key]) != int(_said.get(key, 0)):
			_said[key] = system.tally[key]
			_say("%s %d" % [key, system.tally[key]])


func _tell(scene: String, hand: String, longest: int) -> void:
	print("TRIAL %s, hand %s, dial %d: beaten %d, rams %d, hurt %.0f by %s, thrown off the beat %d, on it %d" % [scene, hand, int(field != null), killed, rammed, hurt, hits, thrown[0], thrown[1]])
	if field == null:
		return
	var system := field.system as CallSystem
	var strikes := system.strikes
	var tick_s := 1.0 / Engine.physics_ticks_per_second
	var on := strikes.filter(func(one: Vector2) -> bool: return one.x <= MusicBeat.LATE_S + tick_s or one.y - one.x <= MusicBeat.EARLY_S).size()
	print("TRIAL tally %s, most rows at once %d, rows that stood up on the beat %d of %d" % [system.tally, longest, on, strikes.size()])
