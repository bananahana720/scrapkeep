# smoke: solo timeout=1500s fixed-fps=90
# A new place: add its row to PLACES (stage, how it is won, the middle of its way out and which way that leads); a hall
# whose boss falls by its own rules says won: "fight". Run it alone with --place=NAME, look at it with --trace.
extends SceneTree
# After the win every ball at the way out gets out, whatever the player does with the stick: forward, nothing, left or
# right, from in front of the arches and from behind them, at 60 and 90 steps a second. STUCK is a ball that after LEAVE_S
# is neither out nor back in the open park with a way out it can take. "Can take" is ridden: it is steered to an arch.
# A ball that a ride of the park (a catapult) has in the air at LEAVE_S lands first, within LAND_S, and is asked then.
# Planted: --plant-hold nails the ball down behind the arches, and every park must call that stuck. A hall leaves on its
# own clock after the win, so there the four sticks only show that nothing holds that clock up. A hall whose gates wait
# for a pick holds its clock while they wait, up to the boss's CHOICE_LIMIT_S: there the sticks ride that long and
# LEAVE_S more, and a ball that took a gate during the hold must be out within LEAVE_S.
# --plant-marooned throws every ball back into the park just before LEAVE_S and nails it down where it lands: each of
# them is stuck.
# --plant-pocket puts every ball into a pocket in front of the arches: three walls and a step no ball climbs. No way of
# holding the stick leads out of it, so each of them is stuck too. --plant-yard is a yard of 12 by 30 m closed on all
# sides: the ball may roll along its walls for ever and is as stuck.
# --plant-lane is a lane 12 m wide with an arch behind its closed end; only 40 m back does it open. Whoever looks for the
# arch does not think of turning round there, so each of them is stuck.
# --plant-shut keeps every arch from taking a ball, so nobody gets out of a park that ends at its arches.
# HELP is printed for a ball that finds no arch: how many of eight directions carry it FREE_M away. It never makes it free.
# PLAYERS tells which searching player got a ball to an arch. The first one feels held where the ball hardly moves. Only if
# it fails, the second looks from the same place for as long: it feels held where the ball comes no nearer.
# WALL RULE tells how long the searching player looked and how much of that along walls; both count toward BACK_S. HARD TO FIND: longer than HARD_S.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const Boss := preload("res://src/boss/boss.gd")
const T := preload("res://tests/support/t.gd")

# won: "warden" opens the park as a beaten Warden does, "brindle" and "fight" beat the boss of that world's hall.
# out: the middle of the arches (x, z), or the ball's own place at the win. leads: degrees, 0 is +z and 90 is +x.
# wide, deep: how far to each side and past the arches the way out reaches. Outside of it lies the open park.
# back: nothing leads on past the arches, so a player there rolls back to them. Everywhere else a ball that passed them
# gets out by itself.
const PLACES := {
	"dam": {"stage": 1, "won": "warden", "out": Vector2(0.0, 562.0), "leads": 0.0, "wide": 42.0, "deep": 80.0,
		"also": [[13.0, 17.0, 0.0, ["nothing"], true], [23.0, 25.0, 21.0, ["forward"]], [23.0, -25.0, 21.0, ["forward"]]]},
	"flume": {"stage": 2, "won": "warden", "out": Vector2(300.0, 480.0), "leads": 90.0, "wide": 19.0, "deep": 230.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [23.0, 12.0, 21.0, ["forward"]], [23.0, -12.0, 21.0, ["forward"]]]},
	"brindle": {"stage": 2, "won": "brindle", "leads": 0.0, "wide": INF, "deep": INF, "also": [[23.0, 0.0, 0.0, ["nothing"], true]]},
	"pit": {"stage": 3, "won": "warden", "back": true, "out": Vector2(-10.0, 306.0), "leads": 0.0, "wide": 24.0, "deep": 57.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [-16.0, 16.0, 12.0, ["forward", "nothing"]], [-16.0, -16.0, 28.0, ["forward", "left", "right"]],
			[-51.0, -22.0, 0.0, ["nothing"]], [-45.0, 20.0, 0.0, ["nothing"]]]},
	"sinkhole": {"stage": 4, "won": "warden", "back": true, "out": Vector2(0.0, 305.0), "leads": 180.0, "wide": 24.0, "deep": 40.0,
		"also": [[13.0, 0.0, 0.0, ["nothing"], true], [-16.0, 9.0, 12.0, ["forward", "nothing"]], [-16.0, -9.0, 28.0, ["forward", "left", "right"]],
			[-49.0, 6.6, 0.0, ["nothing", "forward"]], [-83.0, 20.0, 0.0, ["nothing"]], [-45.0, -25.0, 0.0, ["nothing"]], [14.0, -43.0, 0.0, ["nothing"]], [-8.0, -123.0, 0.0, ["nothing"]]]},
}
# also: more starts for this place, with the sticks they are ridden with. true: the ball has its card already; in a hall,
# it has taken the first of the gates that wait for a pick.
# Metres past the arches, metres to the side, speed toward the way out. Every place rides these with every stick.
const STARTS := [[-16.0, 0.0, 21.0], [23.0, 0.0, 0.0]]
const STICKS := {"forward": Vector2(0.0, 1.0), "nothing": Vector2.ZERO, "left": Vector2(-1.0, 0.0), "right": Vector2(1.0, 0.0)}
const RATES: Array[int] = [60, 90]
const LEAVE_S := 20.0
const LAND_S := 15.0
const BACK_S := 30.0
const HARD_S := 15.0
const NEARER_M := 2.0
const NEARER_S := 2
const TRY_S := 3.0
const FREE_M := 10.0
# A ball that starts at most this far in front of the arches with forward held is aimed at one: it must get that card.
const AIMED_M := 20.0
const WIN_S := 20.0
const FIGHT_FRAMES := 9000

var t := T.new("way_out_test")
var game
var offers: Array = []
var pocket: StaticBody3D
var missed := 0
var looked_s := 0.0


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
	# The last boss ends the run, and a hall's pick is given once a run, so the next ride needs a new one.
	if game.run.over or String(game.run.extra.get("brindle_cobalt_picked", "")) != "":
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
	# An arch opens only after it has stood in play for a second: set as soon as they stand, none ever does.
	if T.plant_active("--plant-shut"):
		game.build.gates.playing = func() -> bool: return false
	if carded:
		var took := false
		if row.won == "warden":
			took = await _through_an_arch(hz, way)
		else:
			took = await _through_a_gate(hz)
		if not t.check(label + " has its card", took, game.flow.state_name()):
			return
	# Gates that wait for a pick hold a hall's clock, up to the boss's own limit.
	var held: bool = row.won != "warden" and game.ctx.boss.has_method("choice_open") and game.ctx.boss.choice_open()
	var leave_s := LEAVE_S + (Boss.CHOICE_LIMIT_S if held else 0.0)
	var middle := _middle(row)
	var at := _spot(row, middle + way * start[0] + way.cross(Vector3.UP) * start[1])
	if is_instance_valid(pocket):
		pocket.free()
	var yard: bool = T.plant_active("--plant-yard")
	var lane: bool = T.plant_active("--plant-lane")
	var pocketed: bool = yard or lane or T.plant_active("--plant-pocket")
	if lane and not offers.is_empty():
		at = _pocket(row, offers[0].at - way * 28.0, way, 6.0, 20.0, 0.0)
		await physics_frame
	elif pocketed:
		at = _pocket(row, middle - way * 30.0, way, 15.0 if yard else 5.0, 6.0 if yard else 5.0, 6.0 if yard else 2.0)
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
			player.reset_to(stands, Vector3.ZERO)
			back = await _finds_an_arch(row, hz, way, lies, label, true)
		print("PLAYERS %s: old player: %s, new player: %s" % [label, "yes in %.1f s" % looked_s if first else "no",
			"not asked" if first else "yes in %.1f s" % looked_s if back else "no"])
	if open and not back and not (pocketed and not lane or T.plant_active("--plant-hold") or T.plant_active("--plant-marooned") or T.plant_active("--plant-shut")):
		await _tell_ways(hz, way, stands, label)
	t.check(label + " gets out", back, "STUCK: after %.0f s at %.0v, %.0f m past the arches, %.1f m/s, %s%s" % [left_s, stands, past, mps, game.flow.state_name(),
		", still in the air" if thrown else ", and no arch takes it from there" if open else ""] if not back else "in the open park at %.0v, from there an arch takes it" % stands)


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
		_hold(to)
		await physics_frame
	player.source.hold = {}
	_tell_walls(label + (" (new player: no nearer)" if nearer else " (old player: hardly moved)"), BACK_S, rounds, float(rolled) / hz)
	return false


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


# Where the ball lies in it. half: to each side; deep: toward the arches and back; step: the mouth's height.
func _pocket(row: Dictionary, at: Vector3, way: Vector3, half: float, deep: float, step: float) -> Vector3:
	pocket = StaticBody3D.new()
	pocket.basis = Basis.looking_at(way)
	var top := -INF
	for x in range(-4, 5):
		for z in range(-4, 5):
			top = maxf(top, _spot(row, at + pocket.basis * Vector3(x * half * 0.25, 0.0, z * deep * 0.25)).y)
	# Middle and size, with the mouth away from the arches: floor, back wall, two sides, step.
	for part: Array in [[Vector3(0.0, -1.5, 0.0), Vector3(half * 2.0, 3.0, deep * 2.0)], [Vector3(0.0, 3.0, 0.5 - deep), Vector3(half * 2.0, 6.0, 1.0)],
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
