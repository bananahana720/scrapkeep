# smoke: solo timeout=240s fixed-fps=90
extends SceneTree
# The way out of a park with a river, with the arches that really stand there. Whatever a player does with the stick,
# the ball gets a card and leaves the park: through an arch, or past them, where the water takes it with the nearest
# arch's card. The water takes only a slow ball that presses on, and one that turns back still chooses.
# Alone it rides one ball per arch and start at 90 Hz. All of them: --all --rate=60|90|120 [--park=dam|flume] [--only=NAME]
# Planted: --plant-dry, no bar ever lifts and the water never takes a ball.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const BEFORE_M := 16.0
# Behind the arches, as [metres on from their line, metres to the side].
const PARKS := {
	"dam": {"stage": 1, "behind": [[13.0, 0.0], [23.0, 0.0], [23.0, 25.0], [23.0, -25.0]]},
	"flume": {"stage": 2, "behind": [[13.0, 0.0], [23.0, 0.0], [23.0, 12.0], [23.0, -12.0]]},
}
# A slow ball is one under this speed (DamRide.SLOW_MPS), with what one tick can add.
const SLOW_MPS := 8.6
const OUT_S := 45.0

var t := T.new("exit_ball_test")
var game
var hz := 90
var offers: Array = []
var cards: Array = []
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
	Engine.physics_ticks_per_second = hz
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
	var all := "--all" in args
	for park: String in parks:
		if only in ["", "forward", "letgo"]:
			for arch in 3:
				for mps: float in [8.0, 12.0, 21.0, 28.0] if all else [[12.0, 21.0, 28.0][arch]]:
					for stick: String in ["forward", "letgo"] if all else ["forward"]:
						if only in ["", stick]:
							await _ride(park, "arch %d %.0f m/s" % [arch, mps], arch, [-BEFORE_M, 0.0], mps, stick)
		if only in ["", "behind", "back"]:
			for start: Array in PARKS[park].behind if all else [PARKS[park].behind[2]]:
				for mps: float in [0.0, 12.0, 21.0] if all else [12.0]:
					for stick: String in ["forward", "letgo", "back"] if all else ["forward", "back"]:
						if only == "back" and stick != "back" or only == "behind" and stick == "back":
							continue
						await _ride(park, "behind %s %.0f m/s" % [start, mps], -1, start, mps, stick)
	if not waits.is_empty():
		waits.sort()
		print("EXIT %d Hz forward held, from the arches' line to the card: middle %.1f s, longest %.1f s, of %d" % [hz, waits[waits.size() / 2], waits[-1], waits.size()])
	game.free()
	quit(t.verdict())


func _way(offer: Dictionary) -> Vector3:
	return Vector3(offer.facing.x, 0.0, offer.facing.z).normalized()


# The stick that pushes the ball along `way`, whichever way the camera looks.
func _stick(way: Vector3) -> Dictionary:
	var yaw: float = game.camera.yaw
	return {"move": Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}


func _ride(park: String, start_name: String, arch: int, start: Array, mps: float, stick: String) -> void:
	var player = game.player
	var stage: int = PARKS[park].stage
	var label := "%s %d Hz %s %s" % [park, hz, start_name, stick]
	player.source.hold = {}
	offers = []
	cards = []
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	game.flow.unseal()
	var ticks := 0
	var at := Vector3.INF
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
	player.reset_to(at, way * mps)
	game.camera.snap(way)
	# Turning back it heads for the outer arch that is further away.
	var goal: Dictionary = shown[0] if absf((at - shown[0].at).dot(side)) > absf((at - shown[-1].at).dot(side)) else shown[-1]
	var again := false
	var line_s := -1.0
	var card_s := -1.0
	var card_at := Vector3.ZERO
	ticks = 0
	while game.flow.state in [game.flow.GATES, game.flow.LAUNCH] and game.run.stage == stage and ticks < OUT_S * hz:
		var p: Vector3 = player.shown_position()
		match stick:
			"forward":
				player.source.hold = _stick(way)
			"back":
				var rel: Vector3 = p - goal.at
				again = again or rel.dot(way) < -3.0 and absf(rel.dot(side)) < 3.0
				var to: Vector3 = goal.at - way * 9.0 - p
				player.source.hold = _stick(way if again else Vector3(to.x, 0.0, to.z).normalized())
		if T.plant_active("--plant-dry"):
			game.build.gates.set_physics_process(false)
		await physics_frame
		ticks += 1
		if line_s < 0.0 and (player.shown_position() - shown[0].at).dot(way) >= 0.0:
			line_s = float(ticks) / hz
		if card_s < 0.0 and not cards.is_empty():
			card_s = float(ticks) / hz
			card_at = player.shown_position()
		if T.plant_active("--trace") and ticks % (hz / 2) == 0:
			print("  %.1f s %.1v %.1f m/s %s" % [float(ticks) / hz, player.shown_position(), player.state.velocity.length(), game.flow.state_name()])
	player.source.hold = {}
	var past: float = (card_at - shown[0].at).dot(way)
	print("EXIT %s: line %.1f s, card %.1f s at %.0v, %.0f m past the arches, %.1f m/s, out after %.1f s in %s" % [label, line_s, card_s, card_at, past, taken_mps, float(ticks) / hz, game.flow.state_name()])
	t.check(label + " leaves the park", game.run.stage != stage or game.flow.state == game.flow.BOSS, "%s at %s" % [game.flow.state_name(), player.shown_position()])
	t.check(label + " gets one card", cards.size() == 1, str(cards))
	if card_s < 0.0:
		return
	if stick == "back":
		t.check(label + " gets the card it turned back for", cards[0] == goal.part_id, "%s, wanted %s" % [cards[0], goal.part_id])
	elif past > 2.0:
		var near: Dictionary = shown[0]
		for offer: Dictionary in shown:
			if absf((offer.at - card_at).dot(side)) < absf((near.at - card_at).dot(side)):
				near = offer
		t.check(label + " gets the nearest arch's card", cards[0] == near.part_id, "%s at %s" % [cards[0], card_at])
		if stick == "forward":
			t.check(label + " is taken while it is slow", taken_mps < SLOW_MPS, "%.1f m/s" % taken_mps)
			waits.append(card_s - line_s)


func _start(from: Array, arch: int, start: Array) -> Vector3:
	var way := _way(from[0])
	var middle: Vector3 = (from[0].at + from[-1].at) * 0.5 if arch < 0 else from[mini(arch, from.size() - 1)].at
	var at: Vector3 = middle + way * start[0] + way.cross(Vector3.UP) * start[1]
	return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
