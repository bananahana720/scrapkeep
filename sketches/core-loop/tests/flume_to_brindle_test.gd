# smoke: solo timeout=240s
extends SceneTree

# The ride down the Flume's river ends in Brindle's bowl, which lies elsewhere.
#   curtain  the spray has closed over the picture by the step in which the ball changes place, and is gone within OPEN_S.
#   ball     what the ride asks of the ball is exactly the same in every step with and without the spray, for the same way
#            down; and two whole games, with and without it, keep the ball within NEAR_M and change place in the same step.
#   Brindle  no danger mark, no blow and no announced attack before the spray is gone and the ball has landed.
#   marks    while the spray hides the picture no mark at its edge or in it shows a way; without the spray one stands there.
#   sounds   the end-of-park sting comes first; the launch roar and Brindle's own sound come as the spray opens, one by
#            one, each once, also where the game's clock falls behind the music's; in a pause they wait; a way out that does not lead to a boss roars at once, as before.
# PLANT --plant-tug -> [90 Hz: the ride asks the same of the ball in every step]: the spray slows the ball a little as it closes
# PLANT --plant-at-once -> [90 Hz: the roar and Brindle's sound come while the spray opens]: the ride does not say that it leaves for a boss
# PLANT --plant-bare -> [90 Hz: the spray is shut when the ball changes place]: the river ends without spray, as it did
# PLANT --plant-marks -> [90 Hz: no mark shows a way while the spray hides the picture]: the marks do not know of the spray
# PLANT --plant-two-clocks -> [the game lags behind the music: sting, roar and Brindle's sound are each heard once, in this order]: Brindle's sound waits on the music's clock, as it did
# PLANT --plant-no-wait -> [paused: no sound of the arrival comes in the pause]: the arrival's sounds do not know of the pause

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")
const RIDE := "res://src/world/park/dam_ride.gd"
const COVERS := "_cover(player, maxf(veil, smoothstep(CLOSE_S, SHUT_S, left)))"
const TUG := "\n\tplayer.add_external_accel(Vector3.LEFT * 0.01 * _covered)"
const DRAWN := "return float(_spray.material.get_shader_parameter(\"wash\")) if"
const PARK := "res://src/world/park/park_flume.json"
const DRAWS := "var draws := not AppShell.headless()"

const ORDER := ["stage_cleared", "launched", "boss_arena_entered"]
const APART_S := 0.09
const STING_BY_S := 0.16
const OPENS_FROM_S := 0.12

# A slow machine: the music plays on while the game loses this share of the time.
const LAGS := 0.6
# What a child draws a second otherwise.
const PICTURES := 90.0
const PAUSE_AT_S := 0.2
const PAUSE_S := 1.0
const AUDIO := "res://src/presentation/audio.gd"
const ONE_LINE := "\tif _leaves_shut():\n\t\t_opening.append("
const TWO_CLOCKS := "\tif kind == \"boss_arena_entered\" and _leaves_shut():\n\t\t_clash_at(kind, next_grid(4, engine.clock + int(OPENING_S[kind] * Harmony.RATE)))\n\telif _leaves_shut():\n\t\t_opening.append("
const WAITS := "\tif _paused_now():\n\t\tfor item in _opening:"

const RATES := [60, 90, 120]
const START := Vector2(380.0, 482.0)
const START_MPS := 24.0
const STEERS := Vector2(0.3, 0.0)
const OPEN_S := 0.65
const PLANTS := ["--plant-at-once", "--plant-marks", "--plant-no-wait", "--plant-two-clocks"]
const AFTER_S := 1.5
const LANDS_S := 1.0
# Two runs of the very same game, both without the spray, were up to 0.16 m apart when the machine was busy.
const NEAR_M := 0.3
const THREAT_MOST_S := 20.0
const HIDDEN_FROM := 0.5
const SCREEN := Vector2(1920.0, 1080.0)
const RIDE_MOST_S := 30.0
# A park game takes 1.7 GB.
const AT_ONCE := 3
const WALL_S := 220.0

var t := T.new("flume_to_brindle_test")
var game
var _threats := []



# A ball that is only told where it is.
class Rider extends Node:
	class State:
		var velocity := Vector3.ZERO
	class Tuned:
		const RADIUS := 1.0
		func f(_key: String) -> float:
			return 24.0
	var at := Vector3.ZERO
	var asked := Vector3.ZERO
	var state := State.new()
	var tuning := Tuned.new()
	var intent := Intent.new()

	func shown_position() -> Vector3:
		return at

	func held_heading() -> Vector3:
		return Vector3.RIGHT

	func view_basis() -> Basis:
		return Basis.IDENTITY

	func add_external_accel(accel: Vector3) -> void:
		asked += accel


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--child"):
		_compare()
		return
	SimClock.ticks = true
	var ride: GDScript = load(RIDE)
	ride.source_code = _ride_source(not args.has("--bare"))
	if T.plant_active("--plant-at-once"):
		ride.source_code = ride.source_code.replace("return _covered\n", "return 0.0\n")
	if T.plant_active("--plant-marks"):
		ride.source_code = ride.source_code.replace(DRAWN, "return 0.0 if")
	ride.reload()
	if T.plant_active("--plant-no-wait"):
		_plant_audio(WAITS, WAITS.replace("_paused_now()", "false"))
	if T.plant_active("--plant-two-clocks"):
		_plant_audio(ONE_LINE, TWO_CLOCKS)
	for arg in args:
		if arg.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(arg.substr(5))
	_tell_ride.call_deferred()


func _plant_audio(line: String, instead: String) -> void:
	var audio: GDScript = load(AUDIO)
	assert(audio.source_code.count(line) == 1, "the planted line is gone from %s" % AUDIO)
	audio.source_code = audio.source_code.replace(line, instead)
	audio.reload()


# Every ride has a game of its own: a second ride in one game differs in the last digit by itself.
func _compare() -> void:
	var script: String = get_script().resource_path
	var jobs := []
	for hz: int in RATES:
		for bare: bool in [T.plant_active("--plant-bare"), true]:
			jobs.append({"script": script, "args": ["--child", "--table=park", "--hz=%d" % hz] + (["--bare"] if bare else [])
				+ PLANTS.filter(func(plant): return T.plant_active(plant))})
	var hz_args := ["--child", "--table=park", "--hz=%d" % RATES[0]]
	for how: String in ["--lag", "--pause"]:
		jobs.append({"script": script, "args": hz_args + [how] + PLANTS.filter(func(plant): return T.plant_active(plant))})
	var rides := []
	for result: Dictionary in ChildRuns.run(jobs, WALL_S, AT_ONCE):
		var errors: Array = ChildRuns.summary(result)["errors"]
		var ride := {}
		for line in String(result["log"]).split("\n"):
			if line.begins_with("RIDE "):
				ride = Marshalls.base64_to_variant(line.substr(5))
		t.check("the game ran clean", result["code"] == 0 and not result["timed_out"] and errors.is_empty(), str(errors.slice(0, 2)))
		rides.append(ride)
	for i in RATES.size():
		var label := "%d Hz" % RATES[i]
		if rides[i * 2].is_empty() or rides[i * 2 + 1].is_empty():
			t.check("%s: both games rode" % label, false)
		else:
			_judge(RATES[i], rides[i * 2 + 1], rides[i * 2])
	for case: Array in [["the game lags behind the music", rides[-2]], ["paused", rides[-1]]]:
		_judge_order(case[0], case[1])
	t.check("paused: no sound of the arrival comes in the pause", rides[-1].get("in_pause", ["no ride"]).is_empty(), str(rides[-1].get("in_pause")))
	quit(t.verdict())


func _judge_order(label: String, ran: Dictionary) -> void:
	var told: Array = ran.get("sounds", []).filter(func(cue): return cue[1] in ORDER)
	t.eq("%s: sting, roar and Brindle's sound are each heard once, in this order" % label, told.map(func(cue): return cue[1]), ORDER)
	if told.size() == ORDER.size():
		t.check("%s: they come one by one" % label, told[1][0] - told[0][0] >= APART_S and told[2][0] - told[1][0] >= APART_S, str(told))


func _tell_ride() -> void:
	print("RIDE ", Marshalls.variant_to_base64(await _down_the_river()))
	quit(0)


# The ride's script with its spray drawn, though this run has no window; or with the line that closes it taken out.
func _ride_source(closes: bool) -> String:
	var source: String = (load(RIDE) as GDScript).source_code
	assert(source.contains(COVERS) and source.contains(DRAWS), "the lines that close and draw the spray are gone from %s" % RIDE)
	source = source.replace(DRAWS, "var draws := true")
	return source if closes else source.replace(COVERS, "pass")


# Takes a ride down a way that was already ridden, and tells what it asked of the ball in each step.
func _asked_on(way: Array, hz: int, source: String) -> Array:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	var exit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))["exit"]
	var ride = script.new(exit, 20.0, null, Vector3.RIGHT)
	var ball := Rider.new()
	root.add_child(ball)
	var out := []
	for step: Array in way:
		ball.at = step[0]
		ball.state.velocity = step[1]
		ball.asked = Vector3.ZERO
		var leaves: bool = ride.step(1.0 / hz, ball, [], true)
		out.append([ball.asked, leaves, ride.leaving(step[1], ball)])
	ball.free()
	return out


func _judge(hz: int, bare: Dictionary, ran: Dictionary) -> void:
	var label := "%d Hz" % hz
	t.check("%s: the ride ends in the bowl" % label, ran.cut > 0 and bare.cut > 0, str([bare.cut, ran.cut]))
	t.eq("%s: the ball changes place in the same step" % label, ran.cut, bare.cut)
	var off := 0.0
	for i in mini(ran.way.size(), bare.way.size()):
		off = maxf(off, ran.way[i][0].distance_to(bare.way[i][0]))
	t.check("%s: both balls went the same way" % label, off <= NEAR_M, "%.7f m apart at most" % off)
	var way: Array = ran.way.slice(0, ran.cut - 1)
	var tugged := _ride_source(true).replace(COVERS, COVERS + TUG) if T.plant_active("--plant-tug") else _ride_source(true)
	var asked := _asked_on(way, hz, tugged)
	t.check("%s: the ride asks the same of the ball in every step" % label, asked == _asked_on(way, hz, _ride_source(false)), "%d steps" % asked.size())
	t.check("%s: and it asked for something" % label, asked.any(func(step): return step[0] != Vector3.ZERO))
	t.check("%s: the spray is shut when the ball changes place" % label, ran.shut >= 0.99, "%.2f" % ran.shut)
	t.check("%s: it is gone soon after" % label, ran.open_s <= OPEN_S, "%.2f s" % ran.open_s)
	t.check("%s: the ball has landed within a second" % label, ran.landed_s < LANDS_S, "%.2f s" % ran.landed_s)
	t.check("%s: Brindle threatens only after both" % label, ran.threat_s > maxf(ran.open_s, ran.landed_s), "%.2f s, %s" % [ran.threat_s, ran.threats])
	var hidden: Array = range(mini(ran.washes.size(), bare.marks.size())).filter(func(i): return ran.washes[i] >= HIDDEN_FROM)
	var shown: Array = hidden.filter(func(i): return ran.marks[i] > 0)
	t.check("%s: no mark shows a way while the spray hides the picture" % label, not hidden.is_empty() and shown.is_empty(),
		"%d of %d steps" % [shown.size(), hidden.size()])
	t.check("%s: without the spray one stands there" % label, hidden.any(func(i): return bare.marks[i] > 0))
	t.check("%s: and the marks are back once it is gone" % label, ran.marks[-1] == bare.marks[-1], str([ran.marks[-1], bare.marks[-1]]))
	var told: Array = ran.sounds.filter(func(cue): return cue[1] in ORDER)
	var times: Array = told.map(func(cue): return cue[0])
	print("%s: sounds from the change of place on: %s" % [label, ran.sounds])
	t.eq("%s: the sting, the roar and Brindle's sound are each heard once, in this order" % label, told.map(func(cue): return cue[1]), ORDER)
	if times.size() == ORDER.size():
		t.check("%s: sting, roar and Brindle's sound come one by one" % label, times[1] - times[0] >= APART_S and times[2] - times[1] >= APART_S, str(times))
		t.check("%s: the sting comes at once" % label, times[0] <= STING_BY_S, str(times[0]))
		t.check("%s: the roar and Brindle's sound come while the spray opens" % label, times[1] >= OPENS_FROM_S and times[2] <= OPEN_S, str(times))
	var at_once: Array = bare.sounds.filter(func(cue): return cue[1] == "launched").map(func(cue): return cue[0])
	t.check("%s: without spray the roar comes at once" % label, at_once.size() == 1 and at_once[0] <= 2.0 / hz, str(at_once))


func _down_the_river() -> Dictionary:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.boss_attack_telegraphed.connect(func(id: String, _s: float): _threats.append(id))
	game.events.player_hit.connect(func(_amount: float, source: String): _threats.append("hit by " + source))
	game.ctx.calm = true
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	var player = game.player
	player.source.hold.move = STEERS
	player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, player.tuning.RADIUS + 0.05), Vector3.RIGHT * START_MPS)
	game.camera.snap(Vector3.RIGHT)
	game.flow.unseal()
	game.build.gates.close()
	game.events.reward_chosen.emit("")
	game.ctx.calm = false
	_threats.clear()
	var hz := Engine.physics_ticks_per_second
	var out := {"way": [], "cut": -1, "shut": 0.0, "open_s": INF, "landed_s": INF, "threat_s": INF, "threats": [], "sounds": [], "washes": [], "marks": []}
	var spray: ColorRect = null
	var pause_s := 0.0
	var audio = game.audio()
	audio.bake_now()
	var heard: int = audio.cue_log_total
	var clock: int = audio.engine.clock
	for step in int(RIDE_MOST_S * hz):
		await physics_frame
		if out.cut < 0 or out.landed_s == INF:
			out.way.append([player.ball_position(), player.state.velocity])
		if not is_instance_valid(spray):
			spray = player.get_node_or_null("CrestSpray")
		out.washes.append(_wash(spray))
		out.marks.append(game.hud.edge_markers.markers(SCREEN).size())
		if game.flow.state != game.flow.BOSS:
			heard = audio.cue_log_total
			clock = audio.engine.clock
			continue
		if out.cut < 0:
			out.cut = step + 1
			out.shut = _wash(spray)
		var since: float = float(step + 1 - out.cut) / hz
		if OS.get_cmdline_user_args().has("--lag"):
			audio.clock -= LAGS / hz
		if OS.get_cmdline_user_args().has("--pause") and not out.has("in_pause") and since >= PAUSE_AT_S:
			var before: int = audio.cue_log_total
			paused = true
			for i in int(PAUSE_S * PICTURES):
				await process_frame
			out.in_pause = audio.cues_since(before).filter(func(cue): return cue[0] in ORDER).map(func(cue): return cue[0])
			paused = false
			pause_s = PAUSE_S
		if out.open_s == INF and _wash(spray) <= 0.0:
			out.open_s = since
		if out.landed_s == INF and player.state.grounded:
			out.landed_s = since
		if out.threat_s == INF and (not _threats.is_empty() or not game.ctx.boss.hazards.is_empty()):
			out.threat_s = since
			out.threats = _threats.duplicate() + game.ctx.boss.hazards.map(func(h): return h.attack_id)
		if since >= (AFTER_S if out.threat_s < INF else THREAT_MOST_S):
			break
	for cue: Array in audio.cues_since(heard):
		var at: float = float(cue[3] - clock) / Harmony.RATE
		if at <= AFTER_S + pause_s:
			out.sounds.append([snappedf(at, 0.001), cue[0], cue[1]])
	out.sounds.sort()
	game.free()
	return out


func _wash(spray) -> float:
	return float(spray.material.get_shader_parameter("wash")) if is_instance_valid(spray) else 0.0
