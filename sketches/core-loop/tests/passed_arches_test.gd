# smoke: solo timeout=300s fixed-fps=90
extends SceneTree
# The way out of a park over open sky, with the arches, the deck and the net that really are there. A ball that last rolled
# behind the arches' line, beside the row or because it lay there when they rose, and falls off the deck leaves
# the park with the card of the arch nearest to where it left the deck, and with all that the Warden dropped. The net throws
# back every other ball: one that last rolled before the line, one that sailed since, one that falls while the arches rise, and any
# before the win.
# Each ride ends in a word: "out"; "rests", a ball nobody steers that lies still on the open deck; "back", the net threw it
# back and it had last rolled before the line. A ball that ends before the line, whatever the word, is then steered to an arch
# from where it is, and the arch has to take it: "steered out". Anything else is red.
# A ball that flies past the arches without touching the deck behind them is thrown back too, and is out before the net has
# thrown it a third time. One that stands behind the arches gets out, whichever way it is pushed, and one that is wedged after it has its card
# leaves with the park all the same. The card comes as the ball touches the net, from whatever height it falls, and the ball
# is not seen sinking through the ropes. One that the net throws back may touch the ground deep under it: that is no rolling.
# The arches are one row: a ball between two of them has its card at the line. So the balls that turn round behind the line, and
# those that go on without a card, pass beside the row.
# The lamps that lead to the arches are out from the moment the ball rolls on behind them until the park has ended, and back
# once for a ball that stops there or turns round. Before the line, and in a park without a net, they stay lit.
# Alone it rides a few balls at 90 Hz. All of them: --all --rate=60|90|120 [--park=islands|crown] [--only=past|deep|behind|lamp]
# One share of them, so that several machines can divide them: --share=1/4 to --share=4/4. ROWS says how many it rode.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const PassedArches := preload("res://src/core/passed_arches.gd")
const T := preload("res://tests/support/t.gd")

# "off" is a place over the sky beside the deck, as [metres on from the arches' line, metres to the side].
# "behind" are the places of the standing balls: metres on from the line, and metres to the side. "no_ground" are those of
# them with no deck under them, where the ball stands at the last place before them that has some.
const PARKS := {
	"islands": {"stage": 5, "off": [-30.0, 175.0], "behind": [[4.0, 16.0, 28.0, 40.0, 50.0], [0.0, 10.0, 35.0, 80.0]], "no_ground": [[50.0, 80.0]]},
	"crown": {"stage": 6, "off": [-30.0, 130.0], "behind": [[4.0, 12.0, 20.0, 27.0], [0.0, 10.0, 30.0, 45.0]], "no_ground": [[27.0, 45.0]]},
}
const BEFORE_M := 6.0
const GAP_M := 10.0
const BESIDE_M := 34.0
const FLIES_M := 40.0
const THROWS_MOST := 2
const DEEPER_M := 1.2
# A ball has its card within so many ticks of touching the net, and sinks no further after it.
const TOUCH_TICKS := 3.0
# A lamp goes out within so many ticks of the ball rolling behind the arches, and is back this soon after it stopped there.
const LAMP_TICKS := 3
const LAMP_BACK_S := 1.5
# Parks without a net under them, with water behind the arches and with none.
const NO_NET := [1, 3]
# The lamp hangs on its arch, this near to the middle of it.
const AT_ARCH_M := 8.0
const STILL_MPS := 0.5
const STILL_S := 3.0
const RIDE_S := 40.0
const DROPPED := 60
const IN_THE_ARCH := 4
# The wipe over the picture begins this long after the launch (Flow.LAUNCH_FLIGHT less LaunchTake.COVER_S).
const COUNT_UP_S := 0.36
# A pushed ball is out this soon, or back over the line. Sideways the edge of the deck is further away.
const PUSHED_S := {"forward": 12.0, "back": 12.0, "left": 25.0, "right": 25.0}
# A ball in the park before the line leaves through an arch this soon after it is steered to one.
const STEERED_S := 25.0
# An arch takes the ball this near to its line.
const TAKEN_M := 4.0
# The deck lies no further than this below the arches. Under the sky beside it the ground is far deeper.
const DECK_BELOW_M := 10.0
const EDGE_M := 2.0
# So far under its height the net has stopped a deep fall.
const DEEP_M := 16.0
# The park ends this soon after the card, whatever holds the ball.
const WEDGED_S := 6.0

var t := T.new("passed_arches_test")
var game
var hz := 90
var offers: Array = []
var cards: Array = []
var throws := 0
var words := {}
var share: Array = [1, 1]
var rows := 0
var rode := 0
var net_y := 0.0
var card_mps := 0.0
var card_y := 0.0
var card_at := Vector3.INF
var card_cogs := 0
var card_lying := 0
var payments := 0
var start_parts: Array = []
# What the run was paid for things it found, which can happen on any ride and is not the Warden's drop.
var found: Array = []
var found_pay := 0
var card_found_pay := 0


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var args := OS.get_cmdline_user_args()
	var parks: Array = PARKS.keys()
	var only := ""
	for arg in args:
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--park="):
			parks = [arg.trim_prefix("--park=")]
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--share="):
			share = Array(arg.trim_prefix("--share=").split("/")).map(func(part: String) -> int: return int(part))
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	start_parts = game.run.parts.duplicate()
	game.events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())
	game.events.reward_chosen.connect(func(id: String) -> void:
		cards.append(id)
		card_at = game.player.ball_position()
		card_y = card_at.y
		card_cogs = game.run.cogs
		card_lying = game.build.scrap.cog_value()
		card_found_pay = found_pay
		card_mps = game.player.planar_velocity().length())
	game.events.world_fact.connect(func(fact: String, _at: Vector3) -> void: throws += int(fact == "net_throw"))
	game.events.cogs_collected.connect(func(_amount: int, _total: int) -> void: payments += 1)
	game.events.synergy_discovered.connect(func(id: String, _category: String, _first: bool) -> void:
		found.append(id)
		found_pay += game.flow.BURST_PER_STAGE * game.run.stage)
	var all := "--all" in args
	for park: String in parks:
		if only in ["", "past"]:
			for aside: float in [GAP_M, BESIDE_M]:
				for mps: float in [8.0, 12.0, 21.0, 28.0] if all else [21.0]:
					for stick: String in ["forward", "left", "right", "nothing"] if all else ["forward"]:
						if _mine():
							await _ride(park, aside, mps, stick)
			if _mine():
				await _keeps_the_drop(park)
			if _mine():
				await _thrown_back(park, false)
			if _mine():
				await _thrown_back(park, true)
			if _mine():
				await _falls_as_they_rise(park)
			if game.player.kit.open_sky:
				if _mine():
					await _sails(park)
			if _mine():
				await _before_the_win(park)
			for aside: float in [0.0, GAP_M, BESIDE_M] if all else [GAP_M]:
				for mps: float in [45.0, 60.0] if all else [45.0]:
					for stick: String in ["onward", "forward"]:
						if _mine():
							await _flies(park, aside, mps, stick)
			if _mine():
				await _wedged(park)
		if only in ["", "past", "deep"]:
			if _mine():
				await _falls_deep(park, 12 if all else 6)
		if only in ["", "past", "lamp"]:
			for stick: String in ["forward", "nothing"]:
				if _mine():
					await _lamps_out(park, stick)
			if _mine():
				await _lamps_come_back(park)
			if _mine():
				await _lamps_stay(park, true)
			if _mine():
				await _lamps_stay(park, false)
			if _mine():
				await _lamps_without_a_net(park)
		if only in ["", "behind"]:
			var grid: Array = PARKS[park].behind
			for along: float in grid[0] if all else [grid[0][2]]:
				for aside: float in grid[1] if all else [GAP_M]:
					for lay: bool in [false, true]:
						for stick: String in ["nothing", "forward", "left", "right", "back"] if all else ["forward"]:
							if _mine():
								await _stands(park, along, aside, stick, lay)
			if _mine():
				await _no_ground(park)
		print("COUNT %s %d Hz %s" % [park, hz, words])
		print("ROWS %s %d Hz share %d/%d: %d of %d" % [park, hz, share[0], share[1], rode, rows])
		words = {}
		rows = 0
		rode = 0
	game.free()
	quit(t.verdict())


# Whether the next row belongs to this run's share.
func _mine() -> bool:
	rows += 1
	var mine: bool = rows % share[1] == share[0] % share[1]
	rode += int(mine)
	return mine


func _way(offer: Dictionary) -> Vector3:
	return Vector3(offer.facing.x, 0.0, offer.facing.z).normalized()


# The stick that pushes the ball along `way`, whichever way the camera looks.
func _stick(way: Vector3) -> Dictionary:
	var yaw: float = game.camera.yaw
	return {"move": Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}


func _spot(from: Array, along: float, aside: float) -> Vector3:
	var way := _way(from[0])
	var at: Vector3 = from[from.size() >> 1].at + way * along + way.cross(Vector3.UP) * aside
	return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)


# `at` itself where it has deck under it, or else the last place before it with deck under it and around it.
func _on_deck(at: Vector3, way: Vector3, line_y: float) -> Vector3:
	var side := way.cross(Vector3.UP)
	if game.ctx.terrain.height(at.x, at.z) > line_y - DECK_BELOW_M:
		return at
	for back in 40:
		var spot := at - way * float(back)
		var deck := true
		for near: Vector3 in [Vector3.ZERO, way * EDGE_M, -way * EDGE_M, side * EDGE_M, -side * EDGE_M]:
			deck = deck and game.ctx.terrain.height(spot.x + near.x, spot.z + near.z) > line_y - DECK_BELOW_M
		if deck:
			return spot
	return at


# Whether the ball rolls on the deck. One that falls can touch the ground deep under the net before its fall is stopped.
func _rolls(line_y: float) -> bool:
	return game.player.state.grounded and game.player.ball_position().y > line_y - DECK_BELOW_M


# Steered as a player does who looks for the way out: to a spot before the nearest arch, then through it. The seconds that
# took, or INF when the ball did not leave with one card that an arch gave it. The net's card, below the deck, is none.
func _steered_out(park: String, way: Vector3) -> float:
	var player = game.player
	var goal: Vector3 = offers[0].at
	for offer: Dictionary in offers:
		if offer.at.distance_to(player.ball_position()) < goal.distance_to(player.ball_position()):
			goal = offer.at
	var through := false
	var ticks := 0
	while ticks < STEERED_S * hz and game.run.stage == PARKS[park].stage and game.flow.state != game.flow.BOSS:
		var rel: Vector3 = player.ball_position() - goal
		through = rel.dot(way) < -3.0 and absf(rel.dot(way.cross(Vector3.UP))) < 3.0 or through and rel.dot(way) < 6.0
		var to: Vector3 = way if through else goal - way * 9.0 - player.ball_position()
		player.source.hold = _stick(Vector3(to.x, 0.0, to.z).normalized())
		await physics_frame
		ticks += 1
	player.source.hold = {}
	var by_arch := cards.size() == 1 and absf((card_at - goal).dot(way)) < TAKEN_M and card_at.y > goal.y - TAKEN_M
	print("PASSED     then steered: %s after %.1f s, card %s at %.0v, thrown back %d" % ["out" if by_arch else "NOT OUT", float(ticks) / hz, cards, card_at, throws])
	return float(ticks) / hz if ticks < STEERED_S * hz and by_arch else INF


# The park with its Warden beaten and its arches open, the ball at rest 40 m before them.
func _won(park: String) -> bool:
	game.player.source.hold = {}
	# Every ride starts with the same parts: whoever holds many is offered fewer arches.
	game.run.parts.assign(start_parts)
	offers = []
	game.flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	net_y = game.ctx.terrain.map().air()["net_y"]
	game.flow.unseal()
	for i in 10 * hz:
		if not game.build.gates.offers.is_empty():
			game.player.reset_to(_spot(game.build.gates.offers, -40.0, GAP_M))
			if not offers.is_empty() and game.build.gates.armed(0):
				break
		await physics_frame
	cards = []
	throws = 0
	return t.check("%s %d Hz opens its arches" % [park, hz], offers.size() >= 3 and game.build.gates.armed(0), str(offers.size()))


func _ride(park: String, aside: float, mps: float, stick: String) -> void:
	if not await _won(park):
		return
	var player = game.player
	var shown := offers.duplicate()
	var way := _way(shown[0])
	var side := way.cross(Vector3.UP)
	var label := "%s %d Hz %.0f m aside %.0f m/s %s" % [park, hz, aside, mps, stick]
	player.reset_to(_spot(shown, -BEFORE_M, aside), way * mps)
	game.camera.snap(way)
	var pushes: Vector3 = {"forward": way, "left": -side, "right": side, "nothing": Vector3.ZERO}[stick]
	var rolled := Vector3.INF
	var left_s := 0.0
	var out_s := 0.0
	var still_s := 0.0
	var before_mps := 0.0
	var fall_mps := 0.0
	var low := INF
	var word := ""
	var ticks := 0
	while word == "" and ticks < RIDE_S * hz:
		player.source.hold = _stick(pushes) if pushes != Vector3.ZERO else {}
		if cards.is_empty():
			before_mps = player.planar_velocity().length()
			fall_mps = maxf(-player.state.velocity.y, 0.0)
		await physics_frame
		ticks += 1
		var now := float(ticks) / hz
		if game.run.stage != PARKS[park].stage or game.flow.state == game.flow.BOSS:
			word = "out"
			out_s = now
			break
		if not cards.is_empty():
			low = minf(low, player.ball_position().y)
			continue
		if _rolls(shown[0].at.y):
			rolled = player.ball_position()
			left_s = now
		still_s = still_s + 1.0 / hz if player.state.velocity.length() < STILL_MPS else 0.0
		if throws > 0:
			word = "back" if (rolled - shown[0].at).dot(way) < 0.0 else "LOST"
		elif still_s >= STILL_S:
			word = "rests" if stick == "nothing" else "STUCK"
	player.source.hold = {}
	word = "ROLLS ON" if word == "" else word
	var steered := INF
	print("PASSED %s: %s, last rolled at %.1f s %.0v, card %s at %.0f then %.0f m/s, over after %.1f s, thrown back %d" % [label, word, left_s, rolled, cards, before_mps, card_mps, float(ticks) / hz, throws])
	var ended: Vector3 = player.shown_position()
	var before: bool = word == "back" or word != "out" and word != "LOST" and (player.ball_position() - shown[0].at).dot(way) < 0.0
	if before and (stick in ["left", "right"] or stick == "nothing" and word != "back"):
		steered = await _steered_out(park, way)
	_count("rides", word, before, steered)
	t.check(label + " ends well", word == "out" or word == "rests" and not before or steered < INF, "%s at %.0v, steered out after %.1f s" % [word, ended, steered])
	if word != "out":
		return
	t.check(label + " gets one card", cards.size() == 1, str(cards))
	t.check(label + " is not slowed by its card", card_mps > before_mps - 1.0, "%.1f, then %.1f m/s" % [before_mps, card_mps])
	if (rolled - shown[0].at).dot(way) > 0.0 and throws == 0 and card_y < shown[0].at.y - 5.0:
		var near: Dictionary = shown[0]
		for offer: Dictionary in shown:
			if absf((offer.at - rolled).dot(side)) < absf((near.at - rolled).dot(side)):
				near = offer
		_at_the_touch(label, fall_mps, low)
		t.check(label + " gets the card of the nearest arch", cards[0] == near.part_id, "%s, wanted %s" % [cards[0], near.part_id])


# Whether the card came as the ball touched the net, falling at `fall_mps`, and `low` is no deeper than that.
func _at_the_touch(label: String, fall_mps: float, low: float) -> void:
	var least := net_y - fall_mps * TOUCH_TICKS / hz
	t.check(label + " has its card at the net's touch", card_y <= net_y and card_y > least and low > least,
		"card %.2f m, lowest %.2f m under the net, falling at %.0f m/s" % [net_y - card_y, net_y - low, fall_mps])


# Past the arches high in the air. "onward" is the stick held along the way out, "forward" the one held away from the lens,
# which may turn with the ball.
func _flies(park: String, aside: float, mps: float, stick: String) -> void:
	if not await _won(park):
		return
	var player = game.player
	var shown := offers.duplicate()
	var way := _way(shown[0])
	var label := "%s %d Hz flies past %.0f m aside, %.0f m/s, %s" % [park, hz, aside, mps, stick]
	player.reset_to(_spot(shown, -2.0, aside) + Vector3.UP * FLIES_M, way * mps)
	game.camera.snap(way)
	var landed := false
	var sailed := false
	var ticks := 0
	while cards.is_empty() and throws <= THROWS_MOST and ticks < RIDE_S * hz:
		player.source.hold = _stick(way) if stick == "onward" else {"move": Vector2(0.0, 1.0)}
		await physics_frame
		ticks += 1
		landed = landed or throws == 0 and _rolls(offers[0].at.y)
		sailed = sailed or player.kit.gliding or player.kit.hooked
	player.source.hold = {}
	var word := "out" if not cards.is_empty() else "THROWN AGAIN AND AGAIN" if throws > THROWS_MOST else "NEVER OUT"
	_count("flies", "thrown back, then out" if word == "out" else word, false, INF)
	print("PASSED %s: %s after %.1f s, thrown back %d, at %.0v" % [label, word, float(ticks) / hz, throws, player.shown_position()])
	t.check(label + " does not touch the deck behind, nor sail", not landed and not sailed, "landed %s, sailed %s" % [landed, sailed])
	t.check(label + " is thrown back and then gets out", word == "out" and throws >= 1, "%s, %d throws" % [word, throws])


# The same drop, once for a ball that comes through an open arch and once for one that the net takes out.
func _keeps_the_drop(park: String) -> void:
	var gains := []
	for aside: float in [0.0, BESIDE_M]:
		if not await _won(park):
			return
		var player = game.player
		var way := _way(offers[0])
		player.reset_to(_spot(offers, -BEFORE_M, aside), way * 28.0)
		game.camera.snap(way)
		var cogs: int = game.run.cogs
		var scrap: int = game.run.scrap
		var lay: int = game.build.scrap.cog_value()
		game.events.enemy_killed.emit("warden", _spot(offers, -70.0, 0.0), DROPPED)
		var owed: int = game.build.scrap.cog_value() - lay
		# A few gears in the arch itself are picked up as the card is taken.
		if aside == 0.0:
			game.build.scrap.drop_cogs(offers[offers.size() >> 1].at, IN_THE_ARCH)
		var lying: int = game.build.scrap.cog_value()
		payments = 0
		found.clear()
		found_pay = 0
		card_found_pay = 0
		var shown_s := -1.0
		var card_ticks := 0
		for i in 20 * hz:
			if game.run.stage != PARKS[park].stage or game.flow.state == game.flow.BOSS:
				break
			player.source.hold = _stick(way)
			await physics_frame
			if not cards.is_empty():
				card_ticks += 1
				if shown_s < 0.0 and game.hud.wallet_cogs() == game.run.cogs:
					shown_s = float(card_ticks) / hz
		player.source.hold = {}
		var how := "by the arch" if aside == 0.0 else "by the net"
		t.eq("%s %d Hz %s every gear off the field is paid once" % [park, hz, how], card_cogs - cogs - card_found_pay, lying - card_lying)
		t.eq("%s %d Hz %s nothing is paid after the card" % [park, hz, how], game.run.cogs - found_pay, card_cogs - card_found_pay)
		t.check("%s %d Hz %s the count is up before the picture changes" % [park, hz, how], payments > found.size() and shown_s >= 0.0 and shown_s <= COUNT_UP_S, "%d payments, %.2f s" % [payments, shown_s])
		gains.append([owed, game.run.cogs - cogs - found_pay - (IN_THE_ARCH if aside == 0.0 else 0), game.run.scrap - scrap - found_pay])
		print("PASSED %s %d Hz %s found on the way: %s, paid %d for it" % [park, hz, how, found, found_pay])
	print("PASSED %s %d Hz the Warden's drop [cogs lying, cogs won, scrap won]: by the arch %s, by the net %s" % [park, hz, gains[0], gains[1]])
	t.check("%s %d Hz the net takes the Warden's whole drop along" % [park, hz], gains[1][0] > 0 and gains[1][1] >= gains[1][0] and gains[1][2] >= gains[1][0], str(gains[1]))
	t.eq("%s %d Hz and an open arch gives the same" % [park, hz], gains[0], gains[1])


func _lamps() -> int:
	return game.hud.edge_markers.targets().size()


# Beside the row and over the edge: no lamp in any step until the park has ended.
func _lamps_out(park: String, stick: String) -> void:
	if not await _won(park):
		return
	var way := _way(offers[0])
	game.player.reset_to(_spot(offers, -BEFORE_M, BESIDE_M), way * 21.0)
	game.camera.snap(way)
	var first := _lamps()
	var behind := 0
	var steps := 0
	var lit := 0
	for i in int(RIDE_S) * hz:
		game.player.source.hold = _stick(way) if stick == "forward" else {}
		await physics_frame
		if game.run.stage != PARKS[park].stage or not game.flow.state in [game.flow.GATES, game.flow.LAUNCH]:
			break
		behind += int(_rolls(offers[0].at.y) and (game.player.ball_position() - offers[0].at).dot(way) > 0.0)
		if behind > LAMP_TICKS:
			steps += 1
			lit += int(_lamps() > 0)
	game.player.source.hold = {}
	print("PASSED %s %d Hz lamps, %s: %d before the line, lit in %d of %d steps behind it, card %s" % [park, hz, stick, first, lit, steps, cards])
	t.check("%s %d Hz no lamp leads back a ball on its way out, %s" % [park, hz, stick], first > 0 and steps > hz and lit == 0 and cards.size() == 1, "%d first, lit in %d of %d steps, %s" % [first, lit, steps, cards])


# Beside the row, stopped behind it, and back: the lamps go out once and come back once.
func _lamps_come_back(park: String) -> void:
	if not await _won(park):
		return
	var way := _way(offers[0])
	game.player.reset_to(_spot(offers, -BEFORE_M, BESIDE_M), way * 12.0)
	game.camera.snap(way)
	var was := true
	var out := 0
	var back := 0
	var slow_s := INF
	var back_s := INF
	for i in 15 * hz:
		var along: float = (game.player.ball_position() - offers[0].at).dot(way)
		if back > 0 and along < -BEFORE_M or not cards.is_empty() or throws > 0:
			break
		game.player.source.hold = _stick(-way) if out > 0 else {}
		await physics_frame
		var lit := _lamps() > 0
		out += int(was and not lit)
		back += int(lit and not was)
		if slow_s == INF and out > 0 and game.player.state.velocity.dot(way) < 1.0:
			slow_s = float(i) / hz
		if back_s == INF and back > 0:
			back_s = float(i) / hz
		was = lit
	game.player.source.hold = {}
	print("PASSED %s %d Hz lamps of a ball that turns round: out %d times, back %d times, %.2f s after it was slow" % [park, hz, out, back, back_s - slow_s])
	t.check("%s %d Hz the lamps come back once for a ball that turns round" % [park, hz], out == 1 and back == 1 and was and back_s - slow_s <= LAMP_BACK_S and cards.is_empty() and throws == 0,
		"out %d, back %d, after %.2f s, %s, %d throws" % [out, back, back_s - slow_s, cards, throws])


# A ball that hops before the line, or falls beside the deck there and is thrown back: the lamps stay lit.
func _lamps_stay(park: String, hops: bool) -> void:
	if not await _won(park):
		return
	var way := _way(offers[0])
	var off: Array = PARKS[park].off
	var at := _spot(offers, off[0], off[1])
	if hops:
		game.player.reset_to(_spot(offers, -36.0, GAP_M), way * 8.0)
		game.player.source.press = {"jump_pressed": true}
	else:
		game.player.reset_to(Vector3(at.x, offers[0].at.y, at.z))
	var steps := 0
	var dark := 0
	var air := 0
	while steps < (2 if hops else 15) * hz and throws == 0:
		await physics_frame
		steps += 1
		dark += int(_lamps() == 0)
		air += int(not game.player.state.grounded)
	t.check("%s %d Hz the lamps stay lit for a ball that %s" % [park, hz, "hops before the line" if hops else "falls before the line"], dark == 0 and air > hz / 5 and cards.is_empty() and throws == int(not hops),
		"dark in %d of %d steps, %d in the air, %d throws" % [dark, steps, air, throws])


# Behind the arches of the other parks one lamp goes on leading to one of the arches. PLANT --plant-dark -> [keeps its lamp]
func _lamps_without_a_net(park: String) -> void:
	for stage: int in NO_NET:
		offers = []
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 3:
			await physics_frame
		game.flow.unseal()
		for i in 20 * hz:
			await physics_frame
			if not offers.is_empty():
				break
		if not t.check("%s %d Hz stage %d opens its arches" % [park, hz, stage], not offers.is_empty()):
			continue
		var way := _way(offers[0])
		game.player.reset_to(_spot(offers, 10.0, GAP_M), way * 12.0)
		var steps := 0
		var wrong := 0
		for i in hz:
			await physics_frame
			if game.flow.state != game.flow.GATES:
				break
			steps += 1
			var lamps: Array = [] if T.plant_active("--plant-dark") else game.hud.edge_markers.targets()
			wrong += int(lamps.size() != 1 or not offers.any(func(offer: Dictionary) -> bool:
				return Vector2(offer.at.x - lamps[0].at.x, offer.at.z - lamps[0].at.z).length() < AT_ARCH_M))
		t.check("%s %d Hz stage %d keeps its lamp behind the arches" % [park, hz, stage], steps > hz / 4 and wrong == 0, "not one lamp at an arch in %d of %d steps" % [wrong, steps])


# A ball that falls beside the deck before the line, with `turned` after it had been behind the line and rolled back.
func _thrown_back(park: String, turned: bool) -> void:
	if not await _won(park):
		return
	var way := _way(offers[0])
	if turned:
		game.player.reset_to(_spot(offers, -2.0, BESIDE_M), way * 21.0)
		for i in hz / 3:
			await physics_frame
		t.check("%s %d Hz the ball that turns back had passed the line" % [park, hz], (game.player.ball_position() - offers[0].at).dot(way) > 1.0)
		game.player.reset_to(_spot(offers, -20.0, BESIDE_M), -way * 12.0)
		for i in hz / 3:
			await physics_frame
	var off: Array = PARKS[park].off
	var at := _spot(offers, off[0], off[1])
	game.player.reset_to(Vector3(at.x, offers[0].at.y, at.z))
	await _until_thrown()
	t.check("%s %d Hz a ball that %s is thrown back" % [park, hz, "came back over the line" if turned else "never crossed the line"],
		throws == 1 and cards.is_empty() and game.flow.state == game.flow.GATES, "%d throws, %s, %s" % [throws, cards, game.flow.state_name()])


# A ball that rolled behind the line and then sailed off the deck steers for itself.
func _sails(park: String) -> void:
	if not await _won(park):
		return
	var way := _way(offers[0])
	game.player.reset_to(_spot(offers, PARKS[park].behind[0][1], GAP_M))
	for i in 5:
		await physics_frame
	game.player.reset_to(offers[0].at + way * 70.0, way * 21.0)
	# The jump in the air comes first, then the sail opens on the way down.
	var sailed := false
	game.player.source.press = {"jump_pressed": true}
	for i in 3 * hz:
		game.player.source.hold = {"jump_held": true}
		await physics_frame
		if game.player.kit.gliding:
			sailed = true
			break
	await _until_thrown()
	t.check("%s %d Hz a ball that sailed since it rolled is thrown back" % [park, hz], sailed and throws == 1 and cards.is_empty() and game.flow.state == game.flow.GATES,
		"sailed %s, %d throws, %s, %s" % [sailed, throws, cards, game.flow.state_name()])


# A ball that fell off behind the line just before the win: it has not rolled since the arches stand.
func _falls_as_they_rise(park: String) -> void:
	game.flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	cards = []
	throws = 0
	var slots: Array = game.ctx.terrain.map().gate_slots.map(func(slot: Dictionary) -> Dictionary:
		return {"at": game.ctx.terrain.drop_point(slot.at.x, slot.at.y, 0.0), "facing": slot.facing})
	game.player.reset_to(_spot(slots, PARKS[park].behind[0][0], 0.0))
	for i in 5:
		await physics_frame
	var off: Vector3 = slots[0].at + _way(slots[0]) * 70.0
	game.player.reset_to(off)
	await physics_frame
	game.flow.unseal()
	await _until_thrown()
	t.check("%s %d Hz a ball that falls as the arches rise is thrown back" % [park, hz], throws == 1 and cards.is_empty() and game.flow.state == game.flow.GATES,
		"%d throws, %s, %s" % [throws, cards, game.flow.state_name()])


func _before_the_win(park: String) -> void:
	game.flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
	cards = []
	throws = 0
	for i in 3:
		await physics_frame
	var slots: Array = game.ctx.terrain.map().gate_slots.map(func(slot: Dictionary) -> Dictionary:
		return {"at": Vector3(slot.at.x, 0.0, slot.at.y), "facing": slot.facing})
	var way := _way(slots[0])
	game.player.reset_to(_spot(slots, -BEFORE_M, GAP_M), way * 28.0)
	game.camera.snap(way)
	await _until_thrown(way)
	t.check("%s %d Hz before the win the net throws the ball back" % [park, hz],
		throws == 1 and cards.is_empty() and game.flow.state in [game.flow.STAGE, game.flow.BEACON], "%d throws, %s, %s" % [throws, cards, game.flow.state_name()])


func _until_thrown(pushes := Vector3.ZERO) -> void:
	for i in 15 * hz:
		if throws > 0 or not cards.is_empty():
			break
		game.player.source.hold = _stick(pushes) if pushes != Vector3.ZERO else {}
		await physics_frame
	game.player.source.hold = {}
	for i in 5:
		await physics_frame


# Falls into the net from heights that differ by less than the ball falls in one tick, after it rolled behind the arches.
func _falls_deep(park: String, falls: int) -> void:
	var lowest := INF
	for i in falls:
		if not await _won(park):
			return
		var way := _way(offers[0])
		game.player.reset_to(_spot(offers, PARKS[park].behind[0][1], GAP_M))
		for k in 5:
			await physics_frame
		var from: Vector3 = offers[0].at + way * 70.0
		game.player.reset_to(from + Vector3.UP * DEEPER_M * i / falls, way * 12.0)
		var low := INF
		var fall_mps := 0.0
		for k in 15 * hz:
			if throws > 0 or not cards.is_empty():
				break
			fall_mps = maxf(-game.player.state.velocity.y, 0.0)
			await physics_frame
			low = minf(low, game.player.ball_position().y)
		for k in hz / 4:
			await physics_frame
			low = minf(low, game.player.ball_position().y)
		lowest = minf(lowest, low)
		_at_the_touch("%s %d Hz fall %d of %d" % [park, hz, i + 1, falls], fall_mps, low)
		t.check("%s %d Hz fall %d of %d into the net ends with a card" % [park, hz, i + 1, falls], cards.size() == 1 and throws == 0, "%s, %d throws, lowest %.2f m" % [cards, throws, low])
	print("PASSED %s %d Hz %d falls into the net, the lowest to %.2f m" % [park, hz, falls, lowest])
	# A ball that sailed off the deck, falls into the net and touches the ground under it has still not rolled.
	var passed := PassedArches.new()
	var under: Vector3 = offers[0].at + _way(offers[0]) * 70.0
	under.y = net_y - DEEP_M
	var gives: Array[int] = []
	for catch in 2:
		passed.note(PassedArches.NET_CATCH)
		for tick: Array in [[Vector3.DOWN * 40.0, false], [Vector3.DOWN * 20.0, true], [Vector3.ZERO, true], [Vector3.ZERO, true], [Vector3.UP * 50.0, false]]:
			gives.append(passed.step(1.0 / hz, under, tick[0], tick[1], false, offers, net_y))
	t.check("%s %d Hz the ground under the net is no deck" % [park, hz], gives.max() == -1, str(gives))


# A ball that stands behind the arches. It came there while they stood, or it `lay` there when they rose.
func _stands(park: String, along: float, aside: float, stick: String, lay: bool) -> void:
	var player = game.player
	var at := Vector3.INF
	if lay:
		player.source.hold = {}
		offers = []
		game.flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
		for i in 3:
			await physics_frame
		var slots: Array = game.ctx.terrain.map().gate_slots
		var middle: Dictionary = slots[slots.size() >> 1]
		var facing := Vector3(middle.facing.x, 0.0, middle.facing.z).normalized()
		var line := Vector3(middle.at.x, 0.0, middle.at.y)
		at = _on_deck(line + facing * along + facing.cross(Vector3.UP) * aside, facing, game.ctx.terrain.height(line.x, line.z))
		at = game.ctx.terrain.drop_point(at.x, at.z, player.tuning.RADIUS + 0.05)
		player.reset_to(at)
		for i in 3:
			await physics_frame
		cards = []
		throws = 0
		game.flow.unseal()
		for i in 3 * hz:
			await physics_frame
			if not offers.is_empty() and game.build.gates.armed(0):
				break
	elif not await _won(park):
		return
	else:
		at = _on_deck(_spot(offers, along, aside), _way(offers[0]), offers[0].at.y)
		at = game.ctx.terrain.drop_point(at.x, at.z, player.tuning.RADIUS + 0.05)
		player.reset_to(at)
	var way := _way(offers[0])
	along = (at - offers[0].at).dot(way)
	var side := way.cross(Vector3.UP)
	game.camera.snap(way)
	var label := "%s %d Hz stands %.0f m behind, %.0f m aside, %s, %s" % [park, hz, along, aside, "lay there" if lay else "came there", stick]
	var pushes: Vector3 = {"forward": way, "back": -way, "left": -side, "right": side, "nothing": Vector3.ZERO}[stick]
	var word := ""
	var still_s := 0.0
	var ticks := 0
	# Where the ball last rolled. One that falls off the deck behind the arches may drift over their line in the air.
	var past := along
	while word == "" and ticks < RIDE_S * hz:
		player.source.hold = _stick(pushes) if pushes != Vector3.ZERO else {}
		await physics_frame
		ticks += 1
		if game.run.stage != PARKS[park].stage or game.flow.state == game.flow.BOSS:
			word = "out"
		elif cards.is_empty():
			if _rolls(offers[0].at.y) and throws == 0:
				past = (player.ball_position() - offers[0].at).dot(way)
			still_s = still_s + 1.0 / hz if player.state.velocity.length() < STILL_MPS else 0.0
			if throws > 0:
				word = "back" if past < 0.0 else "LOST"
			elif past < -1.0:
				word = "over the line again"
			elif still_s >= STILL_S:
				word = "rests" if stick == "nothing" else "STUCK"
	player.source.hold = {}
	var seconds := float(ticks) / hz
	word = "NEVER OUT" if word == "" else word
	var steered := INF
	print("PASSED %s: %s after %.1f s, thrown back %d, card %s, at %.0v" % [label, word, seconds, throws, cards, player.shown_position()])
	var before: bool = word != "out" and past < 0.0
	if word == "out":
		t.check(label + " is not thrown back", throws == 0, "%d throws" % throws)
	elif before and stick != "forward":
		steered = await _steered_out(park, way)
	_count("stands", word, before, steered)
	if stick == "nothing":
		t.check(label + " ends well", word == "out" or word == "rests" and not before or steered < INF, "%s, steered out after %.1f s" % [word, steered])
	else:
		t.check(label + " gets out", word == "out" and seconds <= PUSHED_S[stick] or steered < INF, "%s after %.1f s, steered out after %.1f s" % [word, seconds, steered])


# Which of the places of the standing balls have no ground under them: those of the table, and no other.
func _no_ground(park: String) -> void:
	if not await _won(park):
		return
	var middle: Vector3 = offers[offers.size() >> 1].at
	var way := _way(offers[0])
	for along: float in PARKS[park].behind[0]:
		for aside: float in PARKS[park].behind[1]:
			var spot := middle + way * along + way.cross(Vector3.UP) * aside
			var down := PhysicsRayQueryParameters3D.create(Vector3(spot.x, middle.y + DECK_BELOW_M, spot.z), Vector3(spot.x, middle.y - DECK_BELOW_M, spot.z), 1)
			var ground: bool = not root.get_world_3d().direct_space_state.intersect_ray(down).is_empty()
			var stood := _on_deck(spot, way, middle.y)
			var none: bool = [along, aside] in PARKS[park].no_ground
			if none:
				_count("places", "no ground", false, INF)
			t.check("%s %d Hz %.0f m behind, %.0f m aside has %s" % [park, hz, along, aside, "no ground, so the ball stands before it" if none else "ground"],
				ground != none and (stood == spot) != none, "ground %s, the ball stands %.0f m nearer" % [ground, spot.distance_to(stood)])


# How each row was judged, so that a ball that came out by itself is never taken for one that was steered.
func _count(kind: String, word: String, before: bool, steered: float) -> void:
	var how := word
	if before:
		how = "%s before the line, then %s" % [word, "steered out" if steered < INF else "NOT OUT"]
	elif word == "out":
		how = "out by itself"
	var key := "%s: %s" % [kind, how]
	words[key] = words.get(key, 0) + 1


# A ball shut in on all sides takes the card. The launch cannot move it, and the park ends by its own clock.
func _wedged(park: String) -> void:
	if not await _won(park):
		return
	var player = game.player
	var at := _spot(offers, 12.0, 0.0)
	var radius: float = player.tuning.RADIUS
	var cage := StaticBody3D.new()
	for face: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * radius * 6.0
		wall.shape = box
		wall.position = face * radius * 4.1
		cage.add_child(wall)
	root.add_child(cage)
	cage.global_position = at
	player.reset_to(at)
	for i in 5:
		await physics_frame
	game.build.gates.take(1)
	var ticks := 0
	while game.run.stage == PARKS[park].stage and game.flow.state != game.flow.BOSS and ticks < RIDE_S * hz:
		if game.flow.state == game.flow.LAUNCH and player.ball_position().distance_to(at) > radius * 2.0:
			break
		await physics_frame
		ticks += 1
	var held: bool = game.run.stage != PARKS[park].stage or game.flow.state == game.flow.BOSS
	cage.free()
	print("PASSED %s %d Hz wedged with its card: the park ends after %.2f s" % [park, hz, float(ticks) / hz])
	t.check("%s %d Hz a wedged ball leaves with the park" % [park, hz], held and cards.size() == 1 and float(ticks) / hz <= WEDGED_S,
		"%.2f s, %s, %s" % [float(ticks) / hz, cards, game.flow.state_name()])
