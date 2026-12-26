# smoke: solo timeout=240s fixed-fps=90
extends SceneTree
# The way out of a park with a river, with the arches that really stand there. Whatever a player does with the stick,
# the ball gets a card and leaves the park: through an arch, or past them, where the water takes it with the nearest
# arch's card. It never loses speed there, one that steers back still chooses, and before the Warden is beaten the
# exit line does nothing.
# Alone it rides one ball per arch and start at 90 Hz. All of them: --all --rate=60|90|120 [--park=dam|flume] [--only=NAME]
# --only=grid stands a ball with its card in hand on every spot behind and between the arches. --part=I/N rides a share of any of these.
# --only=net: the spots that hold a ball, and the balls the net has to leave alone. --only=wall: under the Dam's wall alone.
# Planted: --plant-no-net, without the net: the Flume's spots turn red, and so does every ball that lies still.
# Planted: --plant-by-speed, still by the ball's speed: the shaken ball turns red.
# Planted: --plant-nailed, a ball nailed under the wall with the net off: every ride hangs.
# Planted: --plant-neighbour, an arch gives the next one's card. --plant-lost, a ball out in the open park never gets on.
# Planted: --plant-both-ways, the Dam's one-way arches also give their card to a ball that rolls back through them.
# Planted: --plant-dry, no bar ever lifts and the water never takes a ball. --plant-twice, the gate gives its part twice.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Parts := preload("res://src/build/parts.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const BEFORE_M := 16.0
# Behind the arches, as [metres on from their line, metres to the side].
const PARKS := {
	"dam": {"stage": 1, "half": 42.0, "behind": [[13.0, 0.0], [23.0, 0.0], [23.0, 25.0], [23.0, -25.0], [23.0, 33.0]]},
	"flume": {"stage": 2, "half": 19.0, "behind": [[13.0, 0.0], [23.0, 0.0], [23.0, 12.0], [23.0, -12.0]]},
}
# From the arches' line to the card with the stick held onward, and behind the arches with no key held.
const PRESSED_S := 3.0
const RESTED_S := 10.0
# A ball that was behind the arches when they rose, with no key held: the water waits for the idle pickup.
const LET_GO_S := 22.0
const LET_GO_KEEPS_S := 18.0
# A ball that lay beyond the exit line when the arches rose has at least this long to choose.
const WAITS_S := 7.0
# The exit line (DamRide.EXIT_LINE_M), metres past the arches, and where a ball turns round before it.
const LINE_M := 19.0
const TURNS_M := 4.0
# How far past either bank the line reaches (DamRide.BESIDE_M), and half an arch's mouth with the ball's radius.
const REACH_M := 60.0
const MOUTH_HALF_M := 5.0
const OUT_S := 45.0
const SLANT := PI / 5.0
# A player who pulls against the water does it this long after the card, then lets go and is out this soon.
const PULLS_S := 5.0
const LETS_GO_S := 20.0
# The grid: metres to the side and past the arches, and how long the water may need to bring a ball up its foot.
const GRID_SIDE := [-30.0, -25.0, -20.0, -15.0, -10.0, -5.0, 0.0, 5.0, 10.0, 15.0, 20.0, 25.0, 30.0]
const GRID_PAST := [-2.0, 3.0, 8.0, 13.0, 18.0]
const GRID_S := 15.0
# Where a ball with its card has lain for good, as [metres past the arches, metres to the side, speed out of the park].
const SPOTS := {
	"dam": [[13.0, 17.0, 0.0], [9.0, 18.0, -3.3]],
	"flume": [[9.0, 8.6, 0.0], [9.0, 10.4, 0.0]],
}
# Under the raised end of the Dam's return wall, rolling back into the park: the water shoves these round for a while.
const UNDER_WALL := [[13.0, 16.0, -3.0], [13.0, 15.6, -3.0], [13.0, 16.4, -3.0], [13.4, 16.0, -3.0], [12.6, 16.0, -3.0]]
# Out in the open park, as [metres past the arches, metres to the side], each from rest and arriving at ROLLS_MPS from four
# sides. At the Flume: where a ball with no card once circled the point it was steered at for 30 s without rolling
# through, and where it had rolled in from.
# At the Dam: against the hall's outer wall, which stands between the ball and the arches, and where it came from.
const LOST := {"dam": [[-10.0, -142.1], [-21.0, -199.0]], "flume": [[-13.1, -24.7], [-33.0, -29.0]]}
const ROLLS_MPS := 8.0
# The speed a player keeps to when looking for an arch.
const SEEKS_MPS := 12.0
# How far ahead a player sees a wall in the way, and how steep it has to be to count as one and not as a slope.
const SEES_M := 30.0
const WALL_UP := 0.4
# From letting go to the next park, as in way_out_test: the ride over the Dam alone takes about ten seconds of it.
const LEAVES_S := 20.0
# A ball that has its card is never slower than SLOW_MPS for longer than this in one piece, even if it gets out later.
const SLOW_MPS := 3.0
const HANGS_S := 5.0
# How long the net has to leave a ball alone.
const SPARED_S := 8.0
const ROLL_MPS := 0.7

var t := T.new("exit_ball_test")
var game
var hz := 90
var offers: Array = []
var cards: Array = []
var from_gates: Array = []
var spares: Array = []
var start_parts: Array = []
# The share of the rides this run takes, as [which, of how many], and how many it has come to.
var part := [0, 1]
var ride := 0
var taken_mps := 0.0
var waits: Array = []


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var args := OS.get_cmdline_user_args()
	var only := ""
	var parks: Array = PARKS.keys()
	for arg in args:
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--park="):
			parks = [arg.trim_prefix("--park=")]
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--part="):
			part = Array(arg.trim_prefix("--part=").split("/")).map(func(n: String) -> int: return int(n))
	Engine.physics_ticks_per_second = hz
	if T.plant_active("--plant-no-net") or T.plant_active("--plant-nailed"):
		_plant("res://src/world/park/exit_net.gd", "const STILL_S := 4.0", "const STILL_S := 1.0e9")
	if T.plant_active("--plant-neighbour"):
		_plant("res://src/build/reward_gates.gd", "var id: String = offers[index][\"part_id\"]", "var id: String = offers[(index + 1) % offers.size()][\"part_id\"]")
	if T.plant_active("--plant-both-ways"):
		_plant("res://src/build/reward_gates.gd", "_one_way = plan.get(\"one_way\", false)", "_one_way = false")
	if T.plant_active("--plant-by-speed"):
		_plant("res://src/world/park/exit_net.gd", "	if at.distance_to(_spot) > SPOT_M:", "	if player.state.velocity.length() >= 1.0:")
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())
	game.events.reward_chosen.connect(func(id: String) -> void:
		cards.append(id)
		taken_mps = game.player.state.velocity.length())
	game.events.part_gained.connect(func(id: String, source: String) -> void:
		if source == "gate":
			from_gates.append(id)
		elif source == "spare":
			spares.append(id))
	if T.plant_active("--plant-twice"):
		game.events.reward_chosen.connect(func(id: String) -> void:
			if Parts.def(id) != null:
				game.run.add_part(id, "gate"))
	start_parts = game.run.parts.duplicate()
	var all := "--all" in args
	for park: String in parks:
		if only in ["", "forward", "letgo"]:
			for arch in 3:
				for mps: float in [2.0, 8.0, 12.0, 21.0, 28.0, 45.0] if all else [[12.0, 21.0, 28.0][arch]]:
					for stick: String in ["forward", "letgo"] if all else ["forward"]:
						if only in ["", stick]:
							await _ride(park, "arch %d %.0f m/s" % [arch, mps], arch, [-BEFORE_M, 0.0], mps, stick)
		if only == {"dam": "side", "flume": "letgo"}[park]:
			for start: Array in LOST[park]:
				for turn: Variant in [null, 0, 90, 180, 270]:
					if _is_mine():
						await _from_out_there(park, start, turn)
		if only in ["", "behind", "back"]:
			for start: Array in PARKS[park].behind if all else [PARKS[park].behind[2]]:
				for mps: float in [0.0, 12.0, 21.0] if all else [12.0]:
					for stick: String in ["forward", "letgo", "back"] if all else ["forward", "back"]:
						if only == "back" and stick != "back" or only == "behind" and stick == "back":
							continue
						await _ride(park, "behind %s %.0f m/s" % [start, mps], -1, start, mps, stick)
		# From the outer places, onward and slanting outward: over a bank or not, the ball leaves with a card.
		if only == "bank":
			for past: float in [3.0, 23.0]:
				for side: float in [-0.6, 0.6]:
					for mps: float in [21.0, 30.0, 45.0]:
						for stick: String in ["forward", "slant"]:
							await _ride(park, "behind %s %.0f m/s" % [[past, side], mps], -1, [past, side * PARKS[park].half], mps, stick)
		if only == "side":
			for start: Array in PARKS[park].behind:
				for stick: String in ["left", "right"]:
					await _ride(park, "behind %s 0 m/s" % [start], -1, start, 0.0, stick)
		if only == "net":
			for spot: Array in SPOTS[park]:
				for stick: String in ["letgo", "pull", "forward"]:
					await _from_a_spot(park, spot, stick)
			await _net_spares(park)
		if only in ["net", "wall"] and park == "dam":
			for spot: Array in UNDER_WALL:
				await _from_a_spot(park, spot, "letgo")
		if only == "grid" and park == "dam":
			for past: float in GRID_PAST:
				for side: float in GRID_SIDE:
					for stick: String in ["letgo", "forward"]:
						if _is_mine():
							await _from_the_grid(park, [past, side], stick)
		if only in ["", "line"]:
			await _before_the_win(park)
			await _ride(park, "arch 1 28 m/s with the Warden's drop", 1, [-BEFORE_M, 0.0], 28.0, "forward", true)
			for mps: float in [12.0, 16.0, 21.0, 28.0] if all else [21.0]:
				await _ride(park, "arch 1 %.0f m/s" % mps, 1, [-BEFORE_M, 0.0], mps, "turn")
			# This one lies still inside the line and turns there, so it always gets the card it steers for.
			await _ride(park, "inside the line", -1, [13.0, 0.0], 0.0, "back")
	if not waits.is_empty():
		waits.sort()
		print("EXIT %d Hz forward held, from the arches' line to the card: middle %.1f s, longest %.1f s, of %d" % [hz, waits[waits.size() / 2], waits[-1], waits.size()])
	game.free()
	quit(t.verdict())


# Runs the game with one line of `path` changed. Before the game is made, so nothing holds the old script yet.
func _plant(path: String, line: String, instead: String) -> void:
	var script: GDScript = load(path)
	t.check("the planted line is there", script.source_code.count(line) == 1, line)
	script.source_code = script.source_code.replace(line, instead)
	t.check("the planted script loads", script.reload() == OK, path)


func _way(offer: Dictionary) -> Vector3:
	return Vector3(offer.facing.x, 0.0, offer.facing.z).normalized()


# Whether the map lets a ball take this arch only on its way out.
func _one_way(offer: Dictionary) -> bool:
	for slot: Dictionary in game.ctx.terrain.map().gate_slots:
		if Vector2(offer.at.x, offer.at.z).distance_to(slot.at) < 1.0:
			return slot.get("one_way", false)
	return false


# The stick that pushes the ball along `way`, whichever way the camera looks.
func _stick(way: Vector3) -> Dictionary:
	var yaw: float = game.camera.yaw
	return {"move": Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}


# With the Warden still up a ball rolls over the exit line and nothing happens.
func _before_the_win(park: String) -> void:
	var player = game.player
	cards = []
	game.flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	var slots: Array = game.ctx.terrain.map().gate_slots
	var way := _way(slots[1])
	var line: Vector3 = Vector3(slots[1].at.x, 0.0, slots[1].at.y) + way * LINE_M
	var from := line - way * 15.0
	player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, player.tuning.RADIUS + 0.05), way * 21.0)
	game.camera.snap(way)
	for i in 3 * hz:
		player.source.hold = _stick(way)
		await physics_frame
	player.source.hold = {}
	var past: float = (player.shown_position() - line).dot(way)
	t.check("%s %d Hz the line does nothing before the win" % [park, hz], past > 5.0 and cards.is_empty() and game.run.stage == PARKS[park].stage and game.flow.state in [game.flow.STAGE, game.flow.BEACON],
		"%.0f m past it, %s, %s" % [past, cards, game.flow.state_name()])


# Whether this run rides the next one, or another share does.
func _is_mine() -> bool:
	ride += 1
	return (ride - 1) % int(part[1]) == int(part[0])


func _ride(park: String, start_name: String, arch: int, start: Array, mps: float, stick: String, drop := false) -> void:
	if not _is_mine():
		return
	var player = game.player
	var stage: int = PARKS[park].stage
	var label := "%s %d Hz %s %s" % [park, hz, start_name, stick]
	player.source.hold = {}
	offers = []
	cards = []
	# Every ride starts with the parts of the first, so none colours the next.
	game.run.parts.assign(start_parts)
	game.build.makers.refresh()
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	game.flow.unseal()
	var ticks := 0
	var at := Vector3.INF
	if arch < 0:
		at = _behind(start)
	while offers.is_empty() and ticks < 10 * hz:
		if at.is_finite():
			player.reset_to(at)
		elif not game.build.gates.offers.is_empty():
			at = _start(game.build.gates.offers, arch, start)
		await physics_frame
		ticks += 1
	if not t.check(label + " sees its arches", offers.size() >= 2, str(offers.size())):
		return
	var shown := offers.duplicate()
	var way := _way(shown[0])
	var side := way.cross(Vector3.UP)
	at = _start(shown, arch, start)
	var aim := way.rotated(Vector3.UP, -signf(start[1]) * SLANT) if stick == "slant" else way
	player.reset_to(at, aim * mps)
	game.camera.snap(aim)
	# Turning back it heads for the outer arch that is further away.
	var goal: Dictionary = shown[0] if absf((at - shown[0].at).dot(side)) > absf((at - shown[-1].at).dot(side)) else shown[-1]
	var again := false
	var turned := false
	var before_mps := 0.0
	var held_mps := 0.0
	from_gates = []
	spares = []
	var spare_due: bool = game.build.makers.has("packed_a_spare")
	var rolled := {}
	var line_s := -1.0
	var card_s := -1.0
	var card_at := Vector3.ZERO
	var owed := 0
	var cogs_before: int = game.run.cogs
	var scrap_before: int = game.run.scrap
	if drop:
		owed = game.build.scrap.cog_value()
		game.events.enemy_killed.emit("warden", shown[0].at.lerp(shown[-1].at, 0.5) + way * 28.0, 60)
		owed = game.build.scrap.cog_value() - owed
	ticks = 0
	while game.flow.state in [game.flow.GATES, game.flow.LAUNCH] and game.run.stage == stage and ticks < OUT_S * hz:
		var p: Vector3 = player.shown_position()
		var steer := stick
		if stick == "turn":
			turned = turned or card_s < 0.0 and (p - shown[0].at).dot(way) > TURNS_M
			steer = "back" if turned else "forward"
		if steer == "back" and card_s >= 0.0 and float(ticks) / hz > card_s + PULLS_S:
			steer = "letgo"
		match steer:
			"letgo":
				player.source.hold = {}
			"left":
				player.source.hold = {"move": Vector2(-1.0, 0.0)}
			"right":
				player.source.hold = {"move": Vector2(1.0, 0.0)}
			"forward", "slant":
				player.source.hold = _stick(aim)
			"back":
				var rel: Vector3 = p - goal.at
				again = again or rel.dot(way) < -3.0 and absf(rel.dot(side)) < 3.0
				var to: Vector3 = goal.at - way * 9.0 - p
				player.source.hold = _stick(way if again else Vector3(to.x, 0.0, to.z).normalized())
		if T.plant_active("--plant-dry"):
			game.build.gates.set_physics_process(false)
		before_mps = player.state.velocity.length()
		await physics_frame
		ticks += 1
		# Steering back: the arch nearest to where the ball first crosses the row, from the ball's own way alone. The row has
		# no gap: it ends half a mouth past its outer arches. The map says which arches give a card only on the way out; a
		# ball that rolls back through one of those, or unsteered through a gap, goes on looking.
		if rolled.is_empty() and steer == "back":
			var was_past: float = (p - shown[0].at).dot(way)
			var is_past: float = (player.shown_position() - shown[0].at).dot(way)
			if (was_past >= 0.0) != (is_past >= 0.0):
				# Asked where the ball is after the step, as the gates do: slantwise past a post that decides.
				var aside := shown.map(func(offer: Dictionary) -> float: return (player.shown_position() - offer.at).dot(side))
				var near := 0
				for i in shown.size():
					if absf(aside[i]) < absf(aside[near]):
						near = i
				# Between two arches the one that stands lit keeps the ball until the other is nearer by LIT_STAY_M.
				var lit: int = game.build.gates.lit()
				if lit >= 0 and absf(aside[lit]) - absf(aside[near]) < RewardGates.LIT_STAY_M:
					near = lit
				var in_row: bool = absf(aside[near]) < RewardGates.REACH_END_M or aside.min() < 0.0 and aside.max() > 0.0
				# From behind the arch itself takes it, and the rest of the row while the stick is held over to a gate.
				var over: float = player.held_heading().dot(side)
				var steered: bool = absf(over) > RewardGates.PRESSES and aside.any(func(off: float) -> bool: return off * over < 0.0)
				if in_row and (is_past >= 0.0 or not _one_way(shown[near]) and (steered or absf(aside[near]) <= RewardGates.REACH)):
					rolled = shown[near]
		if line_s < 0.0 and (player.shown_position() - shown[0].at).dot(way) >= 0.0:
			line_s = float(ticks) / hz
		if card_s < 0.0 and not cards.is_empty():
			card_s = float(ticks) / hz
			card_at = player.shown_position()
			held_mps = before_mps
		if T.plant_active("--trace") and ticks % (hz / 2) == 0:
			print("  %.1f s %.1v %.1f m/s %s" % [float(ticks) / hz, player.shown_position(), player.state.velocity.length(), game.flow.state_name()])
	player.source.hold = {}
	var out_s := float(ticks) / hz
	var past: float = (card_at - shown[0].at).dot(way)
	print("EXIT %s: line %.1f s, card %.1f s at %.0v, %.0f m past the arches, %.1f m/s, out after %.1f s in %s" % [label, line_s, card_s, card_at, past, taken_mps, float(ticks) / hz, game.flow.state_name()])
	# Back before the arches with no key, or over a bank before the exit line, or over it still steering back, or further out
	# than the line reaches: that is the open park, and from there an arch must be in reach.
	var rel_end: Vector3 = player.shown_position() - (shown[0].at + shown[-1].at) * 0.5
	var beside: float = absf(rel_end.dot(side)) - PARKS[park].half
	var over_bank: bool = not stick in ["forward", "slant"] and beside > 0.0 and (rel_end.dot(way) < LINE_M or stick == "turn" or beside > REACH_M)
	if game.flow.state == game.flow.GATES and game.run.stage == stage and (over_bank or stick == "letgo" and rel_end.dot(way) < 0.0):
		var ends: Vector3 = player.shown_position()
		var back_s: float = await _finds_an_arch(shown, way)
		t.check(label + " is in the open park and finds an arch", back_s >= 0.0, "from %.0v, %s" % [ends, "%.1f s" % back_s if back_s >= 0.0 else "never, ends at %.1v" % player.shown_position()])
		return
	if stick in ["back", "turn"] and card_s >= 0.0:
		t.check(label + " leaves soon after it lets go", out_s - card_s <= PULLS_S + LETS_GO_S, "%.1f s after the card" % (out_s - card_s))
	t.check(label + " leaves the park", game.run.stage != stage or game.flow.state == game.flow.BOSS, "%s at %s" % [game.flow.state_name(), player.shown_position()])
	t.check(label + " gets one card", cards.size() == 1, str(cards))
	if card_s < 0.0:
		return
	if drop:
		t.check(label + " takes along all that the Warden dropped", owed > 0 and game.run.cogs - cogs_before >= owed and game.run.scrap - scrap_before >= owed,
			"%d dropped of each, %d cogs and %d scrap in hand" % [owed, game.run.cogs - cogs_before, game.run.scrap - scrap_before])
	if Parts.def(cards[0]) != null:
		# One part from the gate. A full Moss set may add one spare of it, nothing else may.
		t.check(label + " keeps the card's part", from_gates == [cards[0]] and cards[0] in game.run.parts and (spares.is_empty() or spare_due and spares == [cards[0]]),
			"from the gate %s, spare %s" % [from_gates, spares])
	t.check(label + " keeps its speed as the card comes", taken_mps > held_mps - 1.0, "%.1f, then %.1f m/s" % [held_mps, taken_mps])
	# At 12 m/s the bar is up before the ball is through, and it has the middle arch's card before it could turn.
	# One that turned and still slid over the line has left, and the line gives it a card at once and not before.
	if turned and past >= LINE_M:
		t.check(label + " has its card on the line", past < LINE_M + 2.0, "%.1f m past the arches" % past)
	elif stick == "back" or turned:
		t.check(label + " has no card before the line while it steers back", past < 2.0, "%.1f m past the arches" % past)
		# On its way to the outer arch it may roll through another one first. Then it has that arch's card.
		t.check(label + " gets the card of the arch it rolls through", not rolled.is_empty() and cards[0] == rolled.part_id,
			"%s at %.0v, rolls through the arch of %s" % [cards[0], card_at, rolled.get("part_id", "none")])
	elif past > 2.0:
		var near: Dictionary = shown[0]
		for offer: Dictionary in shown:
			if absf((offer.at - card_at).dot(side)) < absf((near.at - card_at).dot(side)):
				near = offer
		t.check(label + " gets the nearest arch's card", cards[0] == near.part_id, "%s at %s" % [cards[0], card_at])
		if stick == "forward" and line_s > 0.0:
			t.check(label + " has its card soon", card_s - line_s <= (PRESSED_S if arch >= 0 else RESTED_S), "%.1f s" % (card_s - line_s))
			if arch >= 0:
				waits.append(card_s - line_s)
			elif start[0] > LINE_M:
				t.check(label + " was beyond the line already and is not taken at once", card_s >= WAITS_S, "%.1f s" % card_s)
		elif stick == "letgo" and line_s >= 0.0:
			t.check(label + " has its card with no key", card_s - line_s <= (RESTED_S if arch >= 0 else LET_GO_S), "%.1f s" % (card_s - line_s))
			if arch < 0:
				t.check(label + " keeps the choice until then", card_s - line_s >= LET_GO_KEEPS_S, "%.1f s" % (card_s - line_s))


# A player who looks for the way out: to a spot before the nearest arch, then through it. Seconds, or -1.
func _finds_an_arch(shown: Array, way: Vector3) -> float:
	var player = game.player
	var side := way.cross(Vector3.UP)
	var goal: Vector3 = shown[0].at
	for offer: Dictionary in shown:
		if offer.at.distance_to(player.shown_position()) < goal.distance_to(player.shown_position()):
			goal = offer.at
	var through := false
	var lost: Vector3 = player.shown_position()
	for i in 30 * hz:
		if T.plant_active("--plant-lost"):
			player.reset_to(lost)
		if game.flow.state != game.flow.GATES:
			player.source.hold = {}
			return float(i) / hz
		var rel: Vector3 = player.shown_position() - goal
		through = rel.dot(way) < -3.0 and absf(rel.dot(side)) < 3.0 or through and rel.dot(way) < 6.0
		# As a player does it: toward the arch's mouth, round a wall in between, and against the ball's own drift, so it
		# does not circle there.
		var to: Vector3 = goal + way * (9.0 if through else -9.0) - player.shown_position()
		to.y = 0.0
		var drift: Vector3 = (to.normalized() if through else _round_walls(to)) * SEEKS_MPS - player.state.velocity
		player.source.hold = _stick(Vector3(drift.x, 0.0, drift.z).limit_length(1.0))
		await physics_frame
	player.source.hold = {}
	return -1.0


# The way nearest to `to` on which no wall stands in sight.
func _round_walls(to: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = game.player.active_body().get_world_3d().direct_space_state
	var from: Vector3 = game.player.shown_position()
	var sees: float = minf(to.length(), SEES_M)
	for turn in 19:
		for hand: float in [1.0, -1.0]:
			var on: Vector3 = to.normalized().rotated(Vector3.UP, hand * turn * PI / 36.0)
			var free := true
			for edge: float in [-1.2, 0.0, 1.2]:
				var beside: Vector3 = on.cross(Vector3.UP) * edge
				var ray := PhysicsRayQueryParameters3D.create(from, from + beside + on * sees)
				ray.exclude = [game.player.active_body().get_rid()]
				var hit := space.intersect_ray(ray)
				free = free and (hit.is_empty() or absf(hit.normal.y) >= WALL_UP)
			if free:
				return on
	return to.normalized()


# A ball stands there with its card, and the water brings it up its foot. Prints what holds one that stays.
func _from_the_grid(park: String, start: Array, stick: String) -> void:
	var player = game.player
	var stage: int = PARKS[park].stage
	var label := "%s %d Hz grid %s %s" % [park, hz, start, stick]
	if not await _with_a_card(stage, start, label):
		return
	var way: Vector3 = _way(game.ctx.terrain.map().gate_slots[0])
	var held := {}
	var ticks := 0
	while game.run.stage == stage and player.shown_position().y < 12.0 and ticks < GRID_S * hz:
		player.source.hold = _stick(way) if stick == "forward" else {}
		await physics_frame
		ticks += 1
		if ticks > hz and player.state.velocity.length() < 1.0:
			for body in player.active_body().get_colliding_bodies():
				held[String(body.name)] = player.shown_position().snappedf(0.1)
	player.source.hold = {}
	t.check(label + " is carried off", game.run.stage != stage or player.shown_position().y >= 12.0,
		"after %.1f s at %.1v, held by %s" % [float(ticks) / hz, player.shown_position(), held])


# The park won, no card taken yet, and the ball out in the open park at `start`.
# `turn` is the way it rolls in, in degrees from the way out, or null for a ball at rest.
func _from_out_there(park: String, start: Array, turn: Variant) -> void:
	var label := "%s %d Hz out there %s %s" % [park, hz, start, "at rest" if turn == null else "rolling in at %d degrees" % turn]
	if not await _with_a_card(PARKS[park].stage, start, label, false):
		return
	var way: Vector3 = _way(offers[0])
	if turn != null:
		game.player.reset_to(_behind(start), way.rotated(Vector3.UP, deg_to_rad(turn)) * ROLLS_MPS)
	var took: float = await _finds_an_arch(offers.duplicate(), way)
	t.check(label + " finds an arch", took >= 0.0, "%.1f s" % took if took >= 0.0 else "never, ends at %.1v" % game.player.shown_position())


# The park won, and the ball at rest at `start` with its card just taken.
func _with_a_card(stage: int, start: Array, label: String, card := true) -> bool:
	var player = game.player
	player.source.hold = {}
	offers = []
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	game.flow.unseal()
	var at: Vector3 = _behind(start)
	var ticks := 0
	while game.flow.state == game.flow.GATES and ticks < 10 * hz and (card or offers.is_empty()):
		player.reset_to(at)
		if card and not offers.is_empty():
			game.build.gates.take(0)
		await physics_frame
		ticks += 1
	player.reset_to(at)
	game.camera.snap(_way(game.ctx.terrain.map().gate_slots[0]))
	return t.check(label + (" has its card" if card else " has no card yet"), game.flow.state == (game.flow.LAUNCH if card else game.flow.GATES), game.flow.state_name())


# "pull" steers back for PULLS_S first. From letting go it has LEAVES_S to be out of the park and
# never lies about for more than HANGS_S.
func _from_a_spot(park: String, spot: Array, stick: String) -> void:
	var player = game.player
	var stage: int = PARKS[park].stage
	var label := "%s %d Hz spot %s %s" % [park, hz, spot, stick]
	if not await _with_a_card(stage, spot, label):
		return
	var way: Vector3 = _way(game.ctx.terrain.map().gate_slots[0])
	player.reset_to(player.shown_position(), way * spot[2])
	if stick == "pull":
		for i in int(PULLS_S * hz):
			player.source.hold = _stick(-way)
			await physics_frame
		t.check(label + " is not taken while it steers back", game.run.stage == stage and game.flow.state == game.flow.LAUNCH, game.flow.state_name())
	var ticks := 0
	var held := {}
	var slow := 0
	var slowest := 0
	var slow_at := Vector3.ZERO
	var nailed: Vector3 = player.shown_position()
	while game.run.stage == stage and game.flow.state == game.flow.LAUNCH and ticks < LEAVES_S * hz:
		player.source.hold = _stick(way) if stick == "forward" else {}
		if T.plant_active("--plant-nailed"):
			player.reset_to(nailed)
		await physics_frame
		ticks += 1
		slow = slow + 1 if player.state.velocity.length() < SLOW_MPS else 0
		if slow > slowest:
			slowest = slow
			slow_at = player.shown_position()
		if player.state.velocity.length() < 1.0:
			for body in player.active_body().get_colliding_bodies():
				held[String(body.name)] = player.shown_position().snappedf(0.1)
	player.source.hold = {}
	print("EXIT %s: out after %.1f s, below %.0f m/s for %.1f s in one piece, last at %.1v" % [label, float(ticks) / hz, SLOW_MPS, float(slowest) / hz, slow_at])
	t.check(label + " never hangs", slowest <= HANGS_S * hz, "%.1f s below %.0f m/s, last at %.1v" % [float(slowest) / hz, SLOW_MPS, slow_at])
	t.check(label + " leaves the park", game.run.stage != stage or game.flow.state == game.flow.BOSS,
		"after %.1f s at %.1v, lay against %s" % [float(ticks) / hz, player.shown_position(), held])


# Balls the net has no business with: one parked before the arches, one that rolls, one that steers back, one without its
# card, and one that lies still while the game is paused.
func _net_spares(park: String) -> void:
	var player = game.player
	var stage: int = PARKS[park].stage
	var way: Vector3
	for what: String in ["parked before the arches", "rolling", "steering back", "without its card"]:
		var label := "%s %d Hz a ball %s" % [park, hz, what]
		var before := what == "parked before the arches"
		var card := what != "without its card"
		if not await _with_a_card(stage, [-40.0 if before else 10.0, 0.0], label, card):
			continue
		way = _way(game.ctx.terrain.map().gate_slots[0])
		var at: Vector3 = player.shown_position()
		var seconds := SPARED_S if card else WAITS_S
		for i in int(seconds * hz):
			var roll := way.cross(Vector3.UP) * ROLL_MPS if what == "rolling" else Vector3.ZERO
			player.reset_to(at + roll * i / hz, roll)
			player.source.hold = _stick(-way) if what == "steering back" else {}
			await physics_frame
		player.source.hold = {}
		t.check(label + " stays", game.run.stage == stage and game.flow.state == (game.flow.LAUNCH if card else game.flow.GATES),
			"%s after %.0f s" % [game.flow.state_name(), seconds])
	# What lies still by its place and not by its speed: a ball shaken over one metre.
	var shaken := "%s %d Hz a ball shaken over one metre at 3 m/s" % [park, hz]
	if await _with_a_card(stage, [10.0, 0.0], shaken):
		var one: Vector3 = player.shown_position()
		var aside := way.cross(Vector3.UP)
		var i := 0
		while game.run.stage == stage and game.flow.state == game.flow.LAUNCH and i < 8 * hz:
			var k := pingpong(3.0 * i / hz, 1.0)
			player.reset_to(one + aside * k, aside * (3.0 if int(3.0 * i / hz) % 2 == 0 else -3.0))
			await physics_frame
			i += 1
		t.check(shaken + " is taken", (game.run.stage != stage or game.flow.state == game.flow.BOSS) and i >= int(3.9 * hz), "after %.1f s" % (float(i) / hz))
	# Its player looks back into the park with no key held. It arrives in the next one looking and rolling ahead.
	var back := "%s %d Hz a ball whose player looks back" % [park, hz]
	if await _with_a_card(stage, [10.0, 0.0], back):
		var lies: Vector3 = player.shown_position()
		game.camera.snap(-way)
		for i in 6 * hz:
			if game.run.stage != stage or game.flow.state != game.flow.LAUNCH:
				break
			player.reset_to(lies)
			await physics_frame
		t.check(back + " is taken", game.run.stage != stage or game.flow.state == game.flow.BOSS, game.flow.state_name())
		if park == "dam" and game.run.stage != stage:
			var ahead: Vector3 = game.ctx.terrain.entry_heading(game.run.stage)
			var v: Vector3 = player.state.velocity
			t.check(back + " arrives rolling ahead", v.dot(ahead) >= 14.0 and v.dot(ahead) <= 28.0, "%.1f m/s ahead" % v.dot(ahead))
			var eye := Vector3(-sin(game.camera.yaw), 0.0, -cos(game.camera.yaw))
			t.check(back + " arrives looking ahead", eye.angle_to(ahead) < 0.2, "%.0f degrees off" % rad_to_deg(eye.angle_to(ahead)))
	var label := "%s %d Hz a ball lying still" % [park, hz]
	if not await _with_a_card(stage, [10.0, 0.0], label):
		return
	var at: Vector3 = player.shown_position()
	for i in 2 * hz:
		player.reset_to(at)
		await physics_frame
	paused = true
	for i in 5 * hz:
		await physics_frame
	paused = false
	for i in hz:
		player.reset_to(at)
		await physics_frame
	t.check(label + " keeps its time through a pause", game.run.stage == stage and game.flow.state == game.flow.LAUNCH, game.flow.state_name())
	for i in 2 * hz:
		if game.run.stage == stage and game.flow.state == game.flow.LAUNCH:
			player.reset_to(at)
		await physics_frame
	t.check(label + " is taken after four seconds of play", game.run.stage != stage or game.flow.state == game.flow.BOSS, game.flow.state_name())


func _behind(start: Array) -> Vector3:
	var slots: Array = game.ctx.terrain.map().gate_slots
	var way := _way(slots[0])
	var middle: Vector2 = (slots[0].at + slots[-1].at) * 0.5
	var at: Vector3 = Vector3(middle.x, 0.0, middle.y) + way * start[0] + way.cross(Vector3.UP) * start[1]
	return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)


func _start(from: Array, arch: int, start: Array) -> Vector3:
	var way := _way(from[0])
	var middle: Vector3 = (from[0].at + from[-1].at) * 0.5 if arch < 0 else from[mini(arch, from.size() - 1)].at
	var at: Vector3 = middle + way * start[0] + way.cross(Vector3.UP) * start[1]
	return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
