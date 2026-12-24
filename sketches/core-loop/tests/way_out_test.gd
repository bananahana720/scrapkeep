# smoke: solo timeout=600s fixed-fps=90
# A new place: add its row to PLACES (stage, how it is won, the middle of its way out and which way that leads); a hall
# whose boss falls by its own rules says won: "fight", one that ends with its last bolt says "bolt". Run it alone with
# --place=NAME, look at it with --trace.
extends SceneTree
# After the win every ball at the way out gets out, whatever the player does with the stick: forward, nothing, left or
# right, from in front of the arches and from behind them, at 60 and 90 steps a second. STUCK is a ball that after LEAVE_S
# is neither out nor somewhere a player gets away from. That is ridden: steered to an arch, round walls, it is out within
# BACK_S, or at least FREE_WAYS of eight directions carry it FREE_M away. A ball that only lies still is not stuck.
# Planted: --plant-hold nails the ball down behind the arches, and every park must call that stuck. A hall leaves on its
# own clock after the win, so there the four sticks only show that nothing holds that clock up.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const RoundWalls := preload("res://tests/support/round_walls.gd")
const T := preload("res://tests/support/t.gd")

# won: "warden" opens the park as a beaten Warden does, "brindle" and "fight" beat the boss of that world's hall.
# "bolt" drives home the last bolt of a hall that ends with one.
# out: the middle of the arches (x, z), or the ball's own place at the win. leads: degrees, 0 is +z and 90 is +x.
# wide, deep: how far to each side and past the arches the way out reaches. Outside of it lies the open park.
# back: nothing leads on past the arches, so a player there rolls back to them. Everywhere else a ball that passed them
# gets out by itself.
const PLACES := {
	"dam": {"stage": 1, "won": "warden", "out": Vector2(0.0, 562.0), "leads": 0.0, "wide": 42.0, "deep": 80.0,
		"also": [[13.0, 17.0, 0.0, ["nothing"], true], [23.0, 25.0, 21.0, ["forward"]], [23.0, -25.0, 21.0, ["forward"]]]},
	"flume": {"stage": 2, "won": "warden", "out": Vector2(300.0, 480.0), "leads": 90.0, "wide": 19.0, "deep": 230.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [23.0, 12.0, 21.0, ["forward"]], [23.0, -12.0, 21.0, ["forward"]]]},
	"brindle": {"stage": 2, "won": "brindle", "leads": 0.0, "wide": INF, "deep": INF},
	"pit": {"stage": 3, "won": "warden", "back": true, "out": Vector2(-10.0, 306.0), "leads": 0.0, "wide": 24.0, "deep": 57.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [-16.0, 16.0, 12.0, ["forward", "nothing"]], [-16.0, -16.0, 28.0, ["forward", "left", "right"]],
			[-51.0, -22.0, 0.0, ["nothing"]], [-45.0, 20.0, 0.0, ["nothing"]]]},
	"sinkhole": {"stage": 4, "won": "warden", "back": true, "out": Vector2(0.0, 305.0), "leads": 180.0, "wide": 24.0, "deep": 40.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [-16.0, 9.0, 12.0, ["forward", "nothing"]], [-16.0, -9.0, 28.0, ["forward", "left", "right"]],
			[-49.0, 6.6, 0.0, ["nothing", "forward"]], [-83.0, 20.0, 0.0, ["nothing"]], [-45.0, -25.0, 0.0, ["nothing"]], [14.0, -43.0, 0.0, ["nothing"]]]},
	# "bolt" skips the fight to its phase 4, so this row is no proof that the fight can be won.
	"waking": {"stage": 4, "won": "bolt", "leads": 0.0, "wide": INF, "deep": INF},
}
# also: more starts for this place, with the sticks they are ridden with. true: the ball has its card already.
# Metres past the arches, metres to the side, speed toward the way out. Every place rides these with every stick.
const STARTS := [[-16.0, 0.0, 21.0], [23.0, 0.0, 0.0]]
const STICKS := {"forward": Vector2(0.0, 1.0), "nothing": Vector2.ZERO, "left": Vector2(-1.0, 0.0), "right": Vector2(1.0, 0.0)}
const RATES: Array[int] = [60, 90]
const LEAVE_S := 20.0
const BACK_S := 20.0
const SEEKS_MPS := 12.0
const TRY_S := 3.0
const FREE_M := 10.0
const FREE_WAYS := 6
# A ball that starts at most this far in front of the arches with forward held is aimed at one: it must get that card.
const AIMED_M := 20.0
const WIN_S := 20.0
const FIGHT_FRAMES := 9000

var t := T.new("way_out_test")
var game
var offers: Array = []
var missed := 0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var places: Array = PLACES.keys()
	var rates := RATES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--place="):
			places = [arg.trim_prefix("--place=")]
		elif arg.begins_with("--rate="):
			rates.assign([int(arg.trim_prefix("--rate="))])
	_begin()
	for place: String in places:
		if not t.check(place + " has a row", PLACES.has(place)):
			continue
		for hz: int in rates:
			Engine.physics_ticks_per_second = hz
			for start: Array in STARTS + PLACES[place].get("also", []):
				for stick: String in start[3] if start.size() > 3 else STICKS.keys():
					await _leave(place, hz, start, stick)
	game.free()
	print("way_out_test: %d rides with forward held went past the arches without a card" % missed)
	quit(t.verdict())


func _begin() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())


func _leave(place: String, hz: int, start: Array, stick: String) -> void:
	var row: Dictionary = PLACES[place]
	# The last boss ends the run, so the next ride needs a new one.
	if game.run.over:
		game.free()
		_begin()
	var player = game.player
	var carded: bool = start.size() > 4 and start[4]
	var label := "%s %d Hz from %.0f past, %.0f aside, %.0f m/s%s, %s" % [place, hz, start[0], start[1], start[2], ", with its card" if carded else "", stick]
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row.leads))
	player.source.hold = {}
	offers = []
	if not t.check(label + " is won", await _win(row, hz, start, way), game.flow.state_name()):
		return
	if carded and not t.check(label + " has its card", await _through_an_arch(hz, way), game.flow.state_name()):
		return
	var middle := _middle(row)
	var at := _spot(row, middle + way * start[0] + way.cross(Vector3.UP) * start[1])
	player.reset_to(at, way * start[2])
	game.camera.snap(way)
	var ticks := 0
	var last := at
	var strays := 0.0
	while not _is_out(row) and ticks < LEAVE_S * hz:
		player.source.hold = {"move": STICKS[stick]} if STICKS[stick] != Vector2.ZERO else {}
		if T.plant_active("--plant-hold"):
			player.reset_to(_spot(row, middle + way * 23.0))
			# This hall leaves on its own clock whatever the ball does, so there the clock is what stands still.
			if row.won == "bolt":
				game.ctx.boss.set_physics_process(false)
		await physics_frame
		ticks += 1
		if ticks == roundi((LEAVE_S - TRY_S) * hz):
			last = player.shown_position()
		elif ticks > (LEAVE_S - TRY_S) * hz:
			strays = maxf(strays, Vector2(player.shown_position().x - last.x, player.shown_position().z - last.z).length())
		if T.plant_active("--trace") and ticks % (hz / 2) == 0:
			print("  %.1f s %.1v %.1f m/s %s" % [float(ticks) / hz, player.shown_position(), player.state.velocity.length(), game.flow.state_name()])
	player.source.hold = {}
	var left_s := float(ticks) / hz
	if _is_out(row):
		print("OUT %s after %.1f s" % [label, left_s])
		t.check(label + " gets out", true)
		return
	# Neither slow nor fast decides, only where it is and whether a player gets away from there.
	var stands: Vector3 = player.shown_position()
	var mps: float = player.state.velocity.length()
	var rel := stands - middle
	var past := rel.dot(way)
	var beside: bool = past > float(row.deep) or absf(rel.dot(way.cross(Vector3.UP))) > float(row.wide)
	# Whoever still holds forward past the arches wants out, on whatever ground the ball came to lie.
	var aimed: bool = stick == "forward" and start[0] < 0.0 and start[0] >= -AIMED_M
	var open: bool = not carded and (past < 0.0 or beside and stick != "forward" or row.get("back", false) and not aimed)
	# A ball that still rolls on under a held stick is not held by anything. That it missed the arches is only counted.
	var rolls: bool = stick == "forward" and strays >= FREE_M and not T.plant_active("--plant-hold")
	if open and past > 0.0 and stick == "forward":
		missed += 1
		print("MISSED %s: %.0f m past the arches without a card" % [label, past])
	var back := open and (rolls or await _finds_an_arch(row, hz, way) or await _gets_away(row, hz, way, stands))
	t.check(label + " gets out", back, "STUCK: after %.0f s at %.0v, %.0f m past the arches, %.1f m/s, %s%s" % [left_s, stands, past, mps, game.flow.state_name(),
		", and it does not get away from there" if open else ""] if not back else "at %.0v a player gets away" % stands)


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


func _is_out(row: Dictionary) -> bool:
	var flow = game.flow
	if row.won == "warden":
		return game.run.stage != row.stage or not flow.state in [flow.GATES, flow.LAUNCH]
	# After the last boss the hall is gone before the state changes: the closing story runs first.
	return game.run.over and flow.run_won or not flow.state in [flow.BOSS, flow.VICTORY]


# A player who looks for the way out: to a spot in front of the nearest arch, then through it.
func _finds_an_arch(row: Dictionary, hz: int, way: Vector3) -> bool:
	if offers.is_empty():
		return false
	var player = game.player
	var goal: Vector3 = offers[0].at
	for offer: Dictionary in offers:
		if offer.at.distance_to(player.shown_position()) < goal.distance_to(player.shown_position()):
			goal = offer.at
	var through := false
	for i in int(BACK_S * hz):
		if _is_out(row) or not game.flow.state == game.flow.GATES:
			player.source.hold = {}
			return true
		if T.plant_active("--plant-hold"):
			player.reset_to(_spot(row, _middle(row) + way * 23.0))
		var rel: Vector3 = player.shown_position() - goal
		through = rel.dot(way) < -3.0 and absf(rel.dot(way.cross(Vector3.UP))) < 3.0 or through and rel.dot(way) < 6.0
		var to: Vector3 = goal - way * 9.0 - player.shown_position()
		to.y = 0.0
		var body = player.active_body()
		var on: Vector3 = way if through else RoundWalls.way(body.get_world_3d().direct_space_state, player.shown_position(), body.get_rid(), to)
		_steer(on * SEEKS_MPS - player.state.velocity)
		await physics_frame
	player.source.hold = {}
	return false


# Whether at least FREE_WAYS of eight directions carry the ball FREE_M away from `stands`, each steered straight.
func _gets_away(row: Dictionary, hz: int, way: Vector3, stands: Vector3) -> bool:
	var player = game.player
	var free := 0
	for k in 8:
		player.reset_to(stands, Vector3.ZERO)
		for i in roundi(TRY_S * hz):
			if _is_out(row):
				return true
			if T.plant_active("--plant-hold"):
				player.reset_to(_spot(row, _middle(row) + way * 23.0))
			_steer(way.rotated(Vector3.UP, TAU * k / 8.0))
			await physics_frame
			var off: Vector3 = player.shown_position() - stands
			if Vector2(off.x, off.z).length() >= FREE_M and not T.plant_active("--plant-hold"):
				free += 1
				break
	player.source.hold = {}
	return free >= FREE_WAYS


func _steer(on: Vector3) -> void:
	var yaw: float = game.camera.yaw
	game.player.source.hold = {"move": Vector2(on.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), on.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}
