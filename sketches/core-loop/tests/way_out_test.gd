# smoke: solo timeout=3600s fixed-fps=90
# A new place: add its row to PLACES (stage, how it is won, the middle of its way out and which way that leads); a hall
# whose boss falls by its own rules says won: "fight", one that ends with its last bolt says "bolt". Run it alone with
# --place=NAME and --rate=60 or 90, look at it with --trace, ride it with other dice with --seed=N.
extends SceneTree
# guards: src/core/flow.gd physics_step
# After the win every ball at the way out gets out, whatever the player does with the stick: forward, nothing, left or
# right, from in front of the arches and from behind them, at 60 and 90 steps a second. STUCK is a ball that after LEAVE_S
# is neither out nor back in the open park with a way out it can take. "Can take" is ridden: it is steered to an arch.
# A ball that a ride of the park (a catapult) has in the air at LEAVE_S lands first, within LAND_S, and is asked then. One
# that still rolls or flies is let go and asked where it comes to rest. One that still creeps after REST_S is asked where it
# is then, as it rolls: only a way out it can take makes it free, and CREEPS tells where it was.
# Every ride has a game of its own, so none carries cards, wear or a changed park into the next. What a player does carry
# is ridden on purpose: a card from every park won before (CARDS). And every park and hall is won twice in one game.
# AGAIN: a red ride is ridden AGAIN times more, each from up to half a metre beside its start, and tells how many got out.
# That never makes it green.
# Planted: --plant-hold nails the ball down behind the arches, and every park must call that stuck. A hall leaves on its
# own clock after the win, so there the four sticks only show that nothing holds that clock up. A hall whose gates wait
# for a pick holds its clock while they wait, up to the boss's CHOICE_LIMIT_S: there the sticks ride that long and
# LEAVE_S more, and a ball that took a gate during the hold must be out within LEAVE_S. The fault stops that clock.
# --plant-marooned throws every ball back into the park just before LEAVE_S and nails it down where it lands: each of
# them is stuck.
# --plant-pocket puts every ball into a pocket in front of the arches: three walls and a step no ball climbs. No way of
# holding the stick leads out of it, so each of them is stuck too. --plant-yard is a yard of 12 by 30 m closed on all
# sides: the ball may roll along its walls for ever and is as stuck. --plant-wide-yard is one of 40 by 40 m.
# YARD tells where such a pocket or yard stands: 30 m in front of the arches, or, where something of the park is in the
# way or the ground falls more than FALLS_M, at the nearest free place. A park without any is red.
# --plant-lane is a lane 12 m wide with an arch behind its closed end; only 40 m back does it open. Whoever looks for the
# arch does not think of turning round there, so each of them is stuck.
# --plant-shut keeps every arch from taking a ball, so nobody gets out of a park that ends at its arches.
# HELP is printed for a ball that finds no arch: how many of eight directions carry it FREE_M away. It never makes it free.
# PLAYERS tells which searching player got a ball to an arch. The first one feels held where the ball hardly moves. Only if
# it fails, the second looks from the same place for as long: it feels held where the ball comes no nearer, and it sees
# rock and walls ahead and steers past them as a player does.
# SEES: from the place a row names in `sees`, rock stands between the ball and the arches. The second player is asked there
# alone and has to be through an arch within HARD_S: whoever runs at the rock takes longer. --sees rides nothing else.
# WALL RULE tells how long the searching player looked and how much of that along walls; both count toward BACK_S. HARD TO FIND: longer than HARD_S.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const Boss := preload("res://src/boss/boss.gd")
const T := preload("res://tests/support/t.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")

const SELF_PATH := "res://tests/way_out_test.gd"
const PLACE_TIMEOUT_S := 900.0
const SLICE_RIDE_CAP := 10
const PLACE_ORDER: Array[String] = ["sinkhole", "pit", "dam", "flume", "brindle", "mind", "waking", "islands", "crown"]

# won: "warden" opens the park as a beaten Warden does, "brindle" and "fight" beat the boss of that world's hall. "bolt"
# drives home the last bolt of a hall that ends with one; it skips the fight, so it is no proof that the fight can be won.
# twice: this place is only won twice in one game, its other ways of leaving are not ridden.
# out: the middle of the arches (x, z), or the ball's own place at the win. leads: degrees, 0 is +z and 90 is +x.
# wide, deep: how far to each side and past the arches the way out reaches. Outside of it lies the open park.
# back: nothing leads on past the arches, so a player there rolls back to them. Everywhere else a ball that passed them
# gets out by itself.
const PLACES := {
	"dam": {"stage": 1, "won": "warden", "out": Vector2(0.0, 562.0), "leads": 0.0, "wide": 42.0, "deep": 80.0,
		"also": [[13.0, 17.0, 0.0, ["nothing"], true], [23.0, 25.0, 21.0, ["forward"]], [23.0, -25.0, 21.0, ["forward"]]]},
	"flume": {"stage": 2, "won": "warden", "out": Vector2(300.0, 480.0), "leads": 90.0, "wide": 19.0, "deep": 230.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [23.0, 12.0, 21.0, ["forward"]], [23.0, -12.0, 21.0, ["forward"]]]},
	# Open sky lies behind these two, and no water: past the arches is dry deck, and only the net under its edge takes a
	# ball out. So a ball that lies there untouched has to show that an arch takes it; whoever holds forward has to be out.
	"islands": {"stage": 5, "won": "warden", "twice": true, "out": Vector2(0.0, 668.0), "leads": 0.0, "wide": INF, "deep": 0.0,
		"also": [[-16.0, 10.0, 21.0, ["forward"]], [23.0, 10.0, 21.0, ["forward"]], [23.0, -34.0, 21.0, ["forward"]]]},
	"crown": {"stage": 6, "won": "warden", "twice": true, "out": Vector2(0.0, 574.0), "leads": 0.0, "wide": INF, "deep": 0.0,
		"also": [[-16.0, 10.0, 21.0, ["forward"]], [23.0, 10.0, 21.0, ["forward"]], [23.0, -34.0, 21.0, ["forward"]]]},
	"brindle": {"stage": 2, "won": "brindle", "leads": 0.0, "wide": INF, "deep": INF, "also": [[23.0, 0.0, 0.0, ["nothing"], true]]},
	"pit": {"stage": 3, "won": "warden", "back": true, "out": Vector2(-10.0, 306.0), "leads": 0.0, "wide": 24.0, "deep": 57.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [-16.0, 16.0, 12.0, ["forward", "nothing"]], [-16.0, -16.0, 28.0, ["forward", "left", "right"]],
			[-51.0, -22.0, 0.0, ["nothing"]], [-45.0, 20.0, 0.0, ["nothing"]]]},
	"sinkhole": {"stage": 4, "won": "warden", "back": true, "sees": [120.0, 165.0, 0.0], "out": Vector2(0.0, 305.0), "leads": 180.0, "wide": 24.0, "deep": 40.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [-16.0, 9.0, 12.0, ["forward", "nothing"]], [-16.0, -9.0, 28.0, ["forward", "left", "right"]],
			[-49.0, 6.6, 0.0, ["nothing", "forward"]], [-83.0, 20.0, 0.0, ["nothing"]], [-45.0, -25.0, 0.0, ["nothing"]], [14.0, -43.0, 0.0, ["nothing"]], [-8.0, -123.0, 0.0, ["nothing"]]]},
	"waking": {"stage": 4, "won": "bolt", "twice": true, "leads": 0.0, "wide": INF, "deep": INF},
	"mind": {"stage": 6, "won": "fight", "twice": true, "leads": 0.0, "wide": INF, "deep": INF},
}
# The card a player has from each park won before, in the order of the parks, and the start and sticks ridden with them.
const CARDS: Array[String] = ["rivet_plating", "runner_overclock", "domino_wire"]
const LOADED := [23.0, 0.0, 0.0]
const LOADED_STICKS := ["left", "right"]
# sees: metres past the arches, metres to the side, speed, as in STARTS.
# also: more starts for this place, with the sticks they are ridden with. true: the ball has its card already; in a hall,
# it has taken the first of the gates that wait for a pick.
# Metres past the arches, metres to the side, speed toward the way out. Every place rides these with every stick.
const STARTS := [[-16.0, 0.0, 21.0], [23.0, 0.0, 0.0]]
const STICKS := {"forward": Vector2(0.0, 1.0), "nothing": Vector2.ZERO, "left": Vector2(-1.0, 0.0), "right": Vector2(1.0, 0.0)}
const RATES: Array[int] = [60, 90]
const LEAVE_S := 20.0
const LAND_S := 15.0
const REST_S := 20.0
const REST_MS := 1.0
const BACK_S := 30.0
const AGAIN := 16
const HARD_S := 15.0
const NEARER_M := 2.0
const NEARER_S := 2
const TRY_S := 3.0
# What the second player sees up to SEES_M ahead: rock, where the ground rises more than ROCK_M within SEES_STEP_M, and
# walls, which a ball of EYE_R carried EYE_M above the ground would touch. They look LOOKS - 1 steps of LOOK_STEP to each side.
const SEES_M := 24.0
const SEES_STEP_M := 3.0
const ROCK_M := 2.0
const LOOKS := 8
const LOOK_EVERY_S := 0.1
const DRIVE_MS := 24.0
const EYE_R := 0.8
const EYE_M := 1.8
const WORLD_MASK := 1
const LOOK_STEP := PI / 12.0
const FREE_M := 10.0
# A ball that starts at most this far in front of the arches with forward held is aimed at one: it must get that card.
const AIMED_M := 20.0
const FALLS_M := 6.0
const WIN_S := 20.0
const FIGHT_FRAMES := 9000

var t := T.new("way_out_test")
var game
var offers: Array = []
var pocket: StaticBody3D
var _default_gates_playing: Callable = Callable()
var _eye_query: PhysicsShapeQueryParameters3D = null
var missed := 0
var looked_s := 0.0
var rides := 0
var only_second := 0
var dice := 1
var planted := false
var _slice_index := 0
var _slice_count := 1


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var places: Array = PLACES.keys()
	var rates := RATES.duplicate()
	var only_sees := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--place="):
			places = [arg.trim_prefix("--place=")]
		elif arg.begins_with("--rate="):
			rates.assign([int(arg.trim_prefix("--rate="))])
		elif arg.begins_with("--slice="):
			var parts := arg.trim_prefix("--slice=").split("/")
			if parts.size() == 2 and int(parts[1]) > 0:
				_slice_index = clampi(int(parts[0]), 0, int(parts[1]) - 1)
				_slice_count = int(parts[1])
		elif arg.begins_with("--seed="):
			dice = int(arg.trim_prefix("--seed="))
		elif arg == "--sees":
			only_sees = true
		elif arg.begins_with("--plant-"):
			planted = true
	if places.size() > 1 and not only_sees:
		_run_parallel(places, rates)
		quit(t.verdict())
		return
	for place: String in places:
		if not t.check(place + " has a row", PLACES.has(place)):
			continue
		await _run_place(place, rates, only_sees)
	if is_instance_valid(game):
		game.free()
	print("way_out_test: %d of %d rides with forward held went past the arches without a card" % [missed, rides])
	print("way_out_test: %d of %d rides only the second player got out" % [only_second, rides])
	quit(t.verdict())


func _run_place(place: String, rates: Array[int], only_sees: bool) -> void:
	var row: Dictionary = PLACES[place]
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		if row.has("sees") and not planted and _slice_index == 0:
			await _sees(place, hz)
		if only_sees:
			continue
		if not row.get("twice", false):
			var plan := _place_rides(row)
			for idx: int in plan.size():
				if idx % _slice_count != _slice_index:
					continue
				var item: Dictionary = plan[idx]
				await _ride(place, hz, item["start"], String(item["stick"]), item["cards"])
		if not planted and _slice_index == 0:
			await _twice(place, hz)


static func _place_rides(row: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for start: Array in STARTS + row.get("also", []):
		var sticks: Array = start[3] if start.size() > 3 else STICKS.keys()
		for stick_val: Variant in sticks:
			out.append({"start": start, "stick": String(stick_val), "cards": []})
	var cards := CARDS.slice(0, int(row.stage) - 1)
	if row.won == "warden" and not cards.is_empty():
		for stick: String in LOADED_STICKS:
			out.append({"start": LOADED, "stick": stick, "cards": cards})
	return out


func _parallel_jobs(places: Array, rates: Array[int]) -> Dictionary:
	var ordered: Array[String] = []
	for place: String in PLACE_ORDER:
		if place in places:
			ordered.append(place)
	for place_val: Variant in places:
		var place := String(place_val)
		if not (place in ordered):
			ordered.append(place)
	var base_args: Array[String] = []
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--place=") and not arg.begins_with("--rate=") and not arg.begins_with("--slice="):
			base_args.append(arg)
	var jobs: Array[Dictionary] = []
	var labels: Array[String] = []
	for place: String in ordered:
		var row: Dictionary = PLACES.get(place, {})
		if not bool(row.get("twice", false)) and rates.size() > 1:
			var slices := maxi(1, ceili(float(_place_rides(row).size()) / float(SLICE_RIDE_CAP)))
			for hz: int in rates:
				for s: int in slices:
					var args: Array[String] = ["--place=%s" % place, "--rate=%d" % hz]
					if slices > 1:
						args.append("--slice=%d/%d" % [s, slices])
					args.append_array(base_args)
					jobs.append({"script": SELF_PATH, "fps": 90, "args": args})
					labels.append("%s %d Hz%s" % [place, hz, " (%d/%d)" % [s + 1, slices] if slices > 1 else ""])
		else:
			var args: Array[String] = ["--place=%s" % place]
			if rates.size() == 1:
				args.append("--rate=%d" % rates[0])
			args.append_array(base_args)
			jobs.append({"script": SELF_PATH, "fps": 90, "args": args})
			labels.append(place)
	return {"jobs": jobs, "labels": labels}


func _run_parallel(places: Array, rates: Array[int]) -> void:
	var plan := _parallel_jobs(places, rates)
	var jobs: Array[Dictionary] = plan["jobs"]
	var labels: Array[String] = plan["labels"]
	var width := clampi(OS.get_processor_count(), 2, 8)
	var results: Array = ChildRuns.run(jobs, PLACE_TIMEOUT_S, width)
	for i: int in results.size():
		var result: Dictionary = results[i]
		var label: String = labels[i]
		var summary: Dictionary = ChildRuns.summary(result)
		var errors: Array = summary["errors"]
		var checks: Array = summary["checks"]
		var verdict: String = String(summary["verdict"])
		var fail_lines: Array = checks.filter(func(line: Variant) -> bool: return "-> FAIL" in String(line))
		var clean: bool = int(result["code"]) == 0 and not bool(result["timed_out"]) and errors.is_empty() and verdict.ends_with(": PASS")
		print("way_out %s: exit=%d timeout=%s %.1fs errors=%d checks=%d fails=%d" % [
			label, int(result["code"]), bool(result["timed_out"]), float(result["seconds"]),
			errors.size(), checks.size(), fail_lines.size()])
		if not clean:
			for err: Variant in errors:
				print("  %s error: %s" % [label, String(err)])
			for fl: Variant in fail_lines:
				print("  %s %s" % [label, String(fl)])
		var _ok: bool = t.check("%s ran clean" % label, clean, "exit=%d timeout=%s verdict=%s errors=%d" % [
			int(result["code"]), bool(result["timed_out"]), verdict, errors.size()])


func _begin(with: int, fresh_game := false) -> void:
	if is_instance_valid(pocket):
		pocket.free()
		pocket = null
	offers = []
	if fresh_game and is_instance_valid(game):
		game.free()
		game = null
	if not is_instance_valid(game):
		game = Game.new()
		game.test_mode = true
		game.table = "park"
		root.add_child(game)
		var game_obj: Object = game
		var build_obj: Object = game_obj.get(&"build")
		var gates_obj: Object = build_obj.get(&"gates")
		_default_gates_playing = gates_obj.get(&"playing")
		game.ctx.calm = true
		game.player.source = Intent.Scripted.new()
		game.flow.press_start()
		game.flow.choose_class(1)
		game.events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())
	else:
		var game_obj: Object = game
		var build_obj: Object = game_obj.get(&"build")
		var gates_obj: Object = build_obj.get(&"gates")
		if _default_gates_playing.is_valid():
			gates_obj.set(&"playing", _default_gates_playing)
		var player_obj: Object = game_obj.get(&"player")
		var src_obj: Object = player_obj.get(&"source")
		src_obj.set(&"hold", {})
		src_obj.set(&"press", {})
		var run_obj: Object = game_obj.get(&"run")
		run_obj.set(&"run_id", "")
		var flow_obj: Object = game_obj.get(&"flow")
		var classes: Array = flow_obj.get(&"classes")
		flow_obj.call(&"_begin_run", classes[1], false)
	seed(with)
	game.ctx.rng.seed = with


func _ride(place: String, hz: int, start: Array, stick: String, cards: Array) -> void:
	var carded: bool = start.size() > 4 and start[4]
	var label := "%s %d Hz from %.0f past, %.0f aside, %.0f m/s%s%s, %s" % [place, hz, start[0], start[1], start[2], ", with its card" if carded else "",
		", carrying " + " and ".join(cards) if not cards.is_empty() else "", stick]
	rides += 1
	var why := await _leave(place, hz, start, stick, cards, label, dice, Vector2.ZERO)
	var had := [missed, only_second]
	t.check(label + " gets out", why == "", why)
	if why == "" or planted:
		return
	var home := 0
	var seeds := PackedStringArray()
	for n in AGAIN:
		var with := dice * 1000 + n
		var off := RandomNumberGenerator.new()
		off.seed = with
		var beside := Vector2.from_angle(off.randf() * TAU) * off.randf() * 0.5
		var got: bool = await _leave(place, hz, start, stick, cards, label + " again %d" % n, with, beside) == ""
		home += int(got)
		seeds.append("%d %s" % [with, "out" if got else "STUCK"])
	# The rides more are told here and counted nowhere else.
	missed = had[0]
	only_second = had[1]
	print("AGAIN %s: %d of %d got out, seeds %s" % [label, home, AGAIN, ", ".join(seeds)])


# The second player alone, from a place with rock before the arches.
func _sees(place: String, hz: int) -> void:
	var row: Dictionary = PLACES[place]
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row.leads))
	var label := "%s %d Hz, the second player sees the rock" % [place, hz]
	_begin(dice)
	if not t.check(label + ": won", await _win(row, hz, row.sees, way)):
		return
	var game_obj: Object = game
	var player_obj: Object = game_obj.get("player")
	var cam_obj: Object = game_obj.get("camera")
	var sees_start: Array = row["sees"]
	player_obj.call("reset_to", _spot(row, _middle(row) + way * float(sees_start[0]) + way.cross(Vector3.UP) * float(sees_start[1])))
	cam_obj.call("snap", way)
	var found := await _finds_an_arch(row, hz, way, Vector3.INF, label, true)
	var _soon := t.check(label + " and is soon through an arch", found and looked_s <= HARD_S,
		"took %.1f s, at most %.0f" % [looked_s, HARD_S] if found else "no arch in %.0f s" % BACK_S)


# One ride in a game of its own. Says why the ball is stuck, nothing when it gets out.
func _leave(place: String, hz: int, start: Array, stick: String, cards: Array, label: String, with: int, beside_m: Vector2) -> String:
	var row: Dictionary = PLACES[place]
	_begin(with)
	var player = game.player
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row.leads))
	if not cards.is_empty():
		game.run.parts.assign(cards)
		game.build.makers.refresh()
	if not await _win(row, hz, start, way):
		return "NOT WON: " + game.flow.state_name()
	for card: String in cards:
		if not card in game.run.parts:
			return "LOST ITS CARD %s before the ride, has %s" % [card, game.run.parts]
	# An arch opens only after it has stood in play for a second: set as soon as they stand, none ever does.
	if T.plant_active("--plant-shut"):
		game.build.gates.playing = func() -> bool: return false
	var carded: bool = start.size() > 4 and start[4]
	if carded:
		var took := false
		if row.won == "warden":
			took = await _through_an_arch(hz, way)
		else:
			took = await _through_a_gate(hz)
		if not took:
			return "NO CARD from the %s: %s" % ["arch" if row.won == "warden" else "gate", game.flow.state_name()]
	# Gates that wait for a pick hold a hall's clock, up to the boss's own limit.
	var leave_s := _leave_s(row)
	var middle := _middle(row)
	var at := _spot(row, middle + way * start[0] + way.cross(Vector3.UP) * start[1] + Vector3(beside_m.x, 0.0, beside_m.y))
	var wide: bool = T.plant_active("--plant-wide-yard")
	var yard: bool = wide or T.plant_active("--plant-yard")
	var lane: bool = T.plant_active("--plant-lane")
	var pocketed: bool = yard or lane or T.plant_active("--plant-pocket")
	if lane and not offers.is_empty():
		at = _pocket(row, offers[0].at - way * 28.0, way, 6.0, 20.0, 0.0, false)
		await physics_frame
	elif pocketed:
		at = _pocket(row, middle - way * 30.0, way, 20.0 if wide else 15.0 if yard else 5.0, 20.0 if wide else 6.0 if yard else 5.0, 6.0 if yard else 2.0, true)
		if at == Vector3.INF:
			return "NO FREE PLACE for the yard"
		await physics_frame
	player.reset_to(at, Vector3.ZERO if pocketed else way * start[2])
	game.camera.snap(way)
	var ticks := 0
	var thrown := false
	var lies := Vector3.INF
	while not _is_out(row) and (ticks < leave_s * hz or thrown and ticks < (leave_s + LAND_S) * hz):
		player.source.hold = {"move": STICKS[stick]} if STICKS[stick] != Vector2.ZERO else {}
		if T.plant_active("--plant-hold"):
			player.reset_to(_spot(row, middle + way * 23.0))
			# A hall leaves on its own clock whatever the ball does, so there the clock is what stands still.
			if row.won != "warden":
				game.flow.play_out = 1.0
		if T.plant_active("--plant-marooned") and not thrown and lies == Vector3.INF:
			player.reset_to(_mouth(row, way, 0.0 if ticks > (leave_s - 1.0) * hz else 12.0))
		await physics_frame
		ticks += 1
		var was_thrown := thrown
		thrown = game.world.ride != null or thrown and not player.state.grounded
		if was_thrown and not thrown:
			lies = player.shown_position()
			print("LANDED %s after %.1f s at %.0v" % [label, float(ticks) / hz, lies])
		if T.plant_active("--trace") and ticks % (hz / 2) == 0:
			print("  %.1f s %.1v %.1f m/s %s" % [float(ticks) / hz, player.shown_position(), player.state.velocity.length(), game.flow.state_name()])
	player.source.hold = {}
	var nailed: bool = T.plant_active("--plant-hold") or T.plant_active("--plant-marooned")
	if not nailed and not thrown and not _is_out(row) and not _rests():
		var from: Vector3 = player.shown_position()
		var still := 0
		var waited := 0
		while not _is_out(row) and still < hz and waited < REST_S * hz:
			await physics_frame
			waited += 1
			still = still + 1 if _rests() else 0
		print("ROLLS %s: let go at %.0v, %s after %.1f s at %.0v" % [label, from, "out" if _is_out(row) else "at rest" if still >= hz else "STILL ROLLING", float(waited) / hz, player.shown_position()])
		if not _is_out(row) and still < hz:
			print("CREEPS %s: let go at %.0v, after %.0f s at %.0v, %.1f m/s" % [label, from, REST_S, player.shown_position(), player.state.velocity.length()])
	var left_s := float(ticks) / hz
	if _is_out(row):
		print("OUT %s after %.1f s" % [label, left_s])
		return ""
	# Neither slow nor fast decides, only where it is and whether a player gets away from there.
	var stands: Vector3 = player.shown_position()
	var moves: Vector3 = player.state.velocity
	var rel := stands - middle
	var past := rel.dot(way)
	var beside: bool = past > float(row.deep) or absf(rel.dot(way.cross(Vector3.UP))) > float(row.wide)
	# Whoever still holds forward past the arches wants out, on whatever ground the ball came to lie.
	# Where nothing leads on they roll back, except from a ball that was aimed at an arch: that one must have its card.
	var aimed: bool = not pocketed and stick == "forward" and start[0] < 0.0 and start[0] >= -AIMED_M
	var open: bool = not thrown and not carded and (past < 0.0 or beside and stick != "forward" or row.get("back", false) and not aimed)
	if open and past > 0.0 and stick == "forward":
		missed += 1
		print("MISSED %s: %.0f m past the arches without a card" % [label, past])
	var back := open and await _finds_an_arch(row, hz, way, lies, label, false)
	if open:
		var first := back
		if not first:
			player.reset_to(stands, moves)
			back = await _finds_an_arch(row, hz, way, lies, label, true)
			only_second += int(back)
		print("PLAYERS %s: old player: %s, new player: %s" % [label, "yes in %.1f s" % looked_s if first else "no",
			"not asked" if first else "yes in %.1f s" % looked_s if back else "no"])
	if back:
		print("BACK %s: in the open park at %.0v, from there an arch takes it" % [label, stands])
		return ""
	if open and not (pocketed and not lane or nailed or T.plant_active("--plant-shut")):
		await _tell_ways(hz, way, stands, label)
	return "STUCK: after %.0f s at %.0v, %.0f m past the arches, %.1f m/s, %s%s" % [left_s, stands, past, moves.length(), game.flow.state_name(),
		", still in the air" if thrown else ", and no arch takes it from there" if open else ""]


func _rests() -> bool:
	return game.player.state.grounded and game.player.state.velocity.length() < REST_MS


# The same place won and left two times in one game: what the first visit left behind must not keep the ball in.
func _twice(place: String, hz: int) -> void:
	var row: Dictionary = PLACES[place]
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row.leads))
	var start := [-16.0, 0.0, 21.0]
	_begin(dice, true)
	for visit in 2:
		if game.run.over:
			game.flow.new_run()
		offers = []
		game.player.source.hold = {}
		var why := "NOT WON"
		if await _win(row, hz, start, way):
			why = "STUCK"
			if row.won == "warden":
				game.player.reset_to(_spot(row, _middle(row) + way * start[0]), way * start[2])
				game.camera.snap(way)
			for i in int(_leave_s(row) * hz):
				if _is_out(row):
					why = ""
					break
				game.player.source.hold = {"move": STICKS["forward"]}
				await physics_frame
		t.check("%s %d Hz, the %s time in one game, gets out" % [place, hz, ["first", "second"][visit]], why == "",
			"%s: at %.0v, %s" % [why, game.player.shown_position(), game.flow.state_name()] if why != "" else "")
		if why != "":
			return


# Whether this hall's gates wait for a pick and hold its clock.
func _gates_hold(row: Dictionary) -> bool:
	return row.won != "warden" and game.ctx.boss.has_method("choice_open") and game.ctx.boss.choice_open()


func _leave_s(row: Dictionary) -> float:
	return LEAVE_S + (Boss.CHOICE_LIMIT_S if _gates_hold(row) else 0.0)


# Takes the first of the hall's waiting gates as a player does, rolling in through it once it has armed.
func _through_a_gate(hz: int) -> bool:
	var boss = game.ctx.boss
	var gates: Node = null
	for i in int(WIN_S * hz):
		gates = boss.arena.get_node_or_null("BrindleCobaltGates")
		if gates != null and gates.armed(0):
			break
		await physics_frame
	if gates == null or not gates.armed(0):
		return false
	var offer: Dictionary = gates.offers[0]
	var from: Vector3 = offer.at - offer.facing * 4.0
	from.y = boss.arena.ground(from) + game.player.tuning.RADIUS + 0.05
	game.player.reset_to(from, offer.facing * 8.0)
	for i in 4 * hz:
		if not boss.choice_open():
			break
		await physics_frame
	return boss.brindle_cobalt_picked == offer.part_id


# The place, won, with its way out open.
func _win(row: Dictionary, hz: int, start: Array, way: Vector3) -> bool:
	var flow = game.flow
	flow.enter_stage(row.stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	if row.won == "warden":
		flow.unseal()
		var at := _spot(row, _middle(row) + way * start[0] + way.cross(Vector3.UP) * start[1])
		for i in int(WIN_S * hz):
			if not offers.is_empty():
				return true
			game.player.reset_to(at)
			await physics_frame
		return false
	flow.enter_boss(Vector3.ZERO)
	for i in hz:
		await physics_frame
	if row.won == "brindle":
		BossHarness.defeat(game)
	elif row.won == "bolt":
		game.ctx.boss.jump_to_phase(4)
		for i in roundi(hz * 0.5):
			await physics_frame
		game.ctx.boss.seat_bolt()
	else:
		game.run.set_max_hp(1000000.0)
		await ModuleHarness.fight(game, game.ctx.boss, FIGHT_FRAMES)
	for i in int(WIN_S * hz):
		if flow.state != flow.BOSS:
			return true
		await physics_frame
	return false


# Takes the first arch's card as a player does, rolling in from the front.
func _through_an_arch(hz: int, way: Vector3) -> bool:
	var from: Vector3 = offers[0].at - way * 14.0
	from = game.ctx.terrain.drop_point(from.x, from.z, game.player.tuning.RADIUS + 0.05)
	for i in 2 * hz:
		game.player.reset_to(from)
		await physics_frame
	game.player.reset_to(from, way * 14.0)
	game.camera.snap(way)
	for i in 4 * hz:
		if game.flow.state == game.flow.LAUNCH:
			break
		game.player.source.hold = {"move": Vector2(0.0, 1.0)}
		await physics_frame
	game.player.source.hold = {}
	return game.flow.state == game.flow.LAUNCH


func _middle(row: Dictionary) -> Vector3:
	if row.has("out"):
		return Vector3(row.out.x, 0.0, row.out.y)
	return Vector3(game.player.shown_position().x, 0.0, game.player.shown_position().z)


func _spot(row: Dictionary, at: Vector3) -> Vector3:
	if row.won == "warden":
		return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
	var boss = game.ctx.boss
	if not "arena" in boss:
		return boss.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
	var arena = boss.arena
	if not arena.contains(at):
		at = game.player.shown_position()
	return Vector3(at.x, arena.ground(at) + game.player.tuning.RADIUS + 0.05, at.z)


# The mouth of the catapult that throws farthest back into the park, or a place `aside` metres from it.
func _mouth(row: Dictionary, way: Vector3, aside: float) -> Vector3:
	var launchers: Array = game.world.contraptions[row.stage].launchers
	var back: Dictionary = launchers[0]
	for launcher: Dictionary in launchers:
		if launcher.spec.target.dot(way) < back.spec.target.dot(way):
			back = launcher
	return _spot(row, back.mouth + Vector3.RIGHT * aside)


func _is_out(row: Dictionary) -> bool:
	var flow = game.flow
	if row.won == "warden":
		return game.run.stage != row.stage or not flow.state in [flow.GATES, flow.LAUNCH]
	# After the last boss the hall is gone before the state changes: the closing story runs first.
	return game.run.over and flow.run_won or not flow.state in [flow.BOSS, flow.VICTORY]


# A player who looks for the way out: to a spot in front of the nearest arch, then through it. Where a wall holds the ball
# for a second they roll along it, first the way out's way, then back, each time a second longer. `nearer`: they already
# do so where the ball came less than NEARER_M nearer in NEARER_S.
func _finds_an_arch(row: Dictionary, hz: int, way: Vector3, lies: Vector3, label: String, nearer: bool) -> bool:
	if offers.is_empty():
		return false
	var player = game.player
	var goal: Vector3 = offers[0].at
	for offer: Dictionary in offers:
		if offer.at.distance_to(player.shown_position()) < goal.distance_to(player.shown_position()):
			goal = offer.at
	var through := false
	var was: Vector3 = player.shown_position()
	var round_until := 0
	var rounds := 0
	var along := Vector3.ZERO
	var rolled := 0
	var was_off := INF
	var turn := 0.0
	for i in int(BACK_S * hz):
		if _is_out(row) or not game.flow.state == game.flow.GATES:
			player.source.hold = {}
			looked_s = float(i) / hz
			_tell_walls(label + (" (new player: no nearer)" if nearer else " (old player: hardly moved)"), looked_s, rounds, float(rolled) / hz)
			return true
		if T.plant_active("--plant-hold"):
			player.reset_to(_spot(row, _middle(row) + way * 23.0))
		if T.plant_active("--plant-marooned"):
			player.reset_to(lies)
		var rel: Vector3 = player.shown_position() - goal
		through = rel.dot(way) < -3.0 and absf(rel.dot(way.cross(Vector3.UP))) < 3.0 or through and rel.dot(way) < 6.0
		var to: Vector3 = way if through else goal - way * 9.0 - player.shown_position()
		var off := Vector2(to.x, to.z).length()
		to = Vector3(to.x, 0.0, to.z).normalized()
		var every := NEARER_S * hz if nearer else hz
		if i >= round_until and i % every == 0 and i > 0:
			if was_off - off < NEARER_M and not through if nearer else was.distance_to(player.shown_position()) < 1.0:
				rounds += 1
				off = INF
				round_until = i + (1 + rounds) * hz
				along = to.cross(Vector3.UP)
				along *= signf(along.dot(way) + 0.001) * (1.0 if rounds % 2 == 1 else -1.0)
			was = player.shown_position()
			was_off = INF if through else off
		if i < round_until:
			to = along
			rolled += 1
		elif nearer and not through:
			if i % roundi(hz * LOOK_EVERY_S) == 0:
				turn = _past_what_stands(row, to, turn)
			to = to.rotated(Vector3.UP, turn)
			# They steer against the way the ball drifts, too.
			var player_obj: Object = player
			var state_obj: Object = player_obj.get("state")
			var vel: Vector3 = state_obj.get("velocity")
			var drift: Vector3 = to * DRIVE_MS - vel
			to = Vector3(drift.x, 0.0, drift.z).normalized()
		_hold(to)
		await physics_frame
	player.source.hold = {}
	_tell_walls(label + (" (new player: no nearer)" if nearer else " (old player: hardly moved)"), BACK_S, rounds, float(rolled) / hz)
	return false


# How far the second player turns aside where something stands between the ball and the arch: as little as leads past it,
# and first to the side they already took. They never turn round, so a lane that opens behind them stays a trap.
func _past_what_stands(row: Dictionary, to: Vector3, was: float) -> float:
	if row.won != "warden":
		return 0.0
	if _is_open(to):
		return 0.0
	var side := -1.0 if was < 0.0 else 1.0
	for k in range(1, LOOKS):
		for turn: float in [side * k * LOOK_STEP, -side * k * LOOK_STEP]:
			if _is_open(to.rotated(Vector3.UP, turn)):
				return turn
	return 0.0


func _is_open(to: Vector3) -> bool:
	var game_obj: Object = game
	var ctx_obj: Object = game_obj.get("ctx")
	var terrain_obj: Object = ctx_obj.get("terrain")
	var floor_at := Callable(terrain_obj, "floor_height")
	var space := root.world_3d.direct_space_state
	if _eye_query == null:
		_eye_query = PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = EYE_R
		_eye_query.shape = ball
		_eye_query.collision_mask = WORLD_MASK
	var player_obj: Object = game_obj.get("player")
	var at: Vector3 = player_obj.call("shown_position")
	at.y = float(floor_at.call(at.x, at.z))
	for k in int(SEES_M / SEES_STEP_M):
		var next := at + to * SEES_STEP_M
		next.y = float(floor_at.call(next.x, next.z))
		if next.y - at.y > ROCK_M:
			return false
		_eye_query.transform.origin = at + Vector3.UP * EYE_M
		_eye_query.motion = next - at
		if space.cast_motion(_eye_query)[0] < 1.0:
			return false
		at = next
	return true


func _tell_walls(label: String, looked: float, times: int, seconds: float) -> void:
	print("WALL RULE %s: looked for %.1f s, along walls %d times, %.1f s%s" % [label, looked, times, seconds, ", HARD TO FIND" if seconds > HARD_S else ""])


func _tell_ways(hz: int, way: Vector3, stands: Vector3, label: String) -> void:
	var far: PackedStringArray = []
	var free := 0
	for k in 8:
		game.player.reset_to(stands, Vector3.ZERO)
		var best := 0.0
		for i in roundi(TRY_S * hz):
			_hold(way.rotated(Vector3.UP, TAU * k / 8.0))
			await physics_frame
			var off: Vector3 = game.player.shown_position() - stands
			best = maxf(best, Vector2(off.x, off.z).length())
		far.append("%.0f" % best)
		free += int(best >= FREE_M)
	game.player.source.hold = {}
	print("HELP %s: from %.0v %d of 8 directions lead away, metres in %.0f s: %s" % [label, stands, free, TRY_S, " ".join(far)])


func _hold(to: Vector3) -> void:
	var yaw: float = game.camera.yaw
	game.player.source.hold = {"move": Vector2(to.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), to.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}


# Where the ball lies in it, INF without a free place. half: to each side; deep: toward the arches and back; step: the
# mouth's height. looks: takes the nearest free place, else exactly `first`.
func _pocket(row: Dictionary, first: Vector3, way: Vector3, half: float, deep: float, step: float, looks: bool) -> Vector3:
	var turned := Basis.looking_at(way)
	var at := Vector3.INF
	var ground := Vector2.ZERO
	var tried := 0
	for back in 3:
		for side: int in [0, 1, -1, 2, -2]:
			if at != Vector3.INF:
				break
			var spot := first - way * back * (deep * 2.0 + 4.0) + way.cross(Vector3.UP) * side * (half * 2.0 + 4.0)
			ground = _ground_under(row, spot, turned, half, deep)
			tried += 1
			if not looks or row.won != "warden" or ground.y - ground.x <= FALLS_M and _is_empty(spot, turned, half, deep, ground.y):
				at = spot
	if at == Vector3.INF:
		print("YARD no free place for the yard, %d tried" % tried)
		return at
	var top := ground.y
	print("YARD at (%.0f, %.0f), place %d, the ground under it differs by %.1f m" % [at.x, at.z, tried, top - ground.x])
	pocket = StaticBody3D.new()
	pocket.basis = turned
	# The floor reaches down to the lowest ground, so no wall stands in the air.
	var thick := maxf(3.0, top - ground.x + 2.0)
	# Middle and size, with the mouth away from the arches: floor, back wall, two sides, step.
	for part: Array in [[Vector3(0.0, -thick * 0.5, 0.0), Vector3(half * 2.0, thick, deep * 2.0)], [Vector3(0.0, 3.0, 0.5 - deep), Vector3(half * 2.0, 6.0, 1.0)],
			[Vector3(0.5 - half, 3.0, 0.0), Vector3(1.0, 6.0, deep * 2.0)], [Vector3(half - 0.5, 3.0, 0.0), Vector3(1.0, 6.0, deep * 2.0)],
			[Vector3(0.0, step * 0.5, deep - 0.5), Vector3(half * 2.0, step, 1.0)]]:
		if part[1].y <= 0.0:
			continue
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.position = part[0]
		pocket.add_child(shape)
	pocket.position = Vector3(at.x, top, at.z)
	game.add_child(pocket)
	return pocket.position + Vector3.UP * (game.player.tuning.RADIUS + 0.05)


# The lowest and the highest ground under it, corners and sides included.
func _ground_under(row: Dictionary, at: Vector3, turned: Basis, half: float, deep: float) -> Vector2:
	var found := Vector2(INF, -INF)
	for x in range(-4, 5):
		for z in range(-4, 5):
			var y: float = _spot(row, at + turned * Vector3(x * half * 0.25, 0.0, z * deep * 0.25)).y
			found = Vector2(minf(found.x, y), maxf(found.y, y))
	return found


func _is_empty(at: Vector3, turned: Basis, half: float, deep: float, top: float) -> bool:
	var body = game.player.active_body()
	var box := BoxShape3D.new()
	box.size = Vector3(half * 2.0, 5.0, deep * 2.0)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = box
	ask.transform = Transform3D(turned, Vector3(at.x, top + 3.5, at.z))
	ask.exclude = [body.get_rid()]
	return body.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()
