# smoke: solo fixed-fps=60 timeout=900s (four parks are really rolled)
extends SceneTree

# The ball goes through a reward arch that is still shut and gets its card once the bar is up, from behind. From the card
# on the goal's lamp leads onward to the way out, and never back to the arches. Prints where the lamp pointed before that.
# One park: --park=NAME

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const SPEEDS: Array[float] = [8.0, 18.0, 28.0]
const PARKS := {"dam": 1, "flume": 2, "pit": 3, "sinkhole": 4}
const BEFORE_M := 9.0
const OUT_S := 45.0
## The lamp glides round the edge to its new place.
const GLIDE_S := 1.0
## This close to the way out the ball may pass it.
const ARRIVED_M := 15.0
const AT_ARCH_M := 6.0

var t := T.new("lamp_after_arch_test")
var game
var hz := 60
var cards: Array = []


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.reward_chosen.connect(func(id: String) -> void: cards.append(id))
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park="):
			only = arg.trim_prefix("--park=")
	var rolled := 0
	for park: String in PARKS:
		if only != "" and park != only:
			continue
		for i in RATES.size():
			hz = RATES[i]
			Engine.physics_ticks_per_second = hz
			for arch in 3:
				await _roll(park, arch, SPEEDS[(arch + i) % SPEEDS.size()])
				rolled += 1
	t.check("every park was rolled", rolled >= 9, str(rolled))
	game.free()
	quit(t.verdict())


func _roll(park: String, arch: int, mps: float) -> void:
	var player = game.player
	var stage: int = PARKS[park]
	var label := "%s %d Hz arch %d at %.0f m/s" % [park, hz, arch, mps]
	player.source.hold = {}
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1200:
		if game.run.stage == stage and game.ctx.terrain.is_ready(stage):
			break
		await physics_frame
	await physics_frame
	cards = []
	game.flow.unseal()
	var gates = game.build.gates
	var ticks := 0
	while (not gates.is_open() or not gates.visible) and ticks < 10 * hz:
		if gates.is_open():
			player.reset_to(_before(gates.offers, arch % gates.offers.size(), mps))
		await physics_frame
		ticks += 1
	if not t.check(label + ": its arches stand", gates.is_open() and gates.visible and gates.offers.size() >= 2):
		return
	arch %= gates.offers.size()
	var arches: Array = gates.offers.map(func(offer): return offer["at"])
	var facing: Vector3 = gates.offers[arch]["facing"]
	var line: Vector3 = arches[arch]
	player.reset_to(_before(gates.offers, arch, mps), facing * mps)
	game.camera.snap(facing)
	var marks = game.hud.edge_markers
	var crossed := -1
	var card := -1
	var shut := false
	# Ticks, by where the lamp pointed.
	var before := {"onward": 0, "back": 0, "none": 0}
	var after := {"onward": 0, "back": 0, "none": 0}
	var to_arch := 0
	var drawn_back := 0
	var first_back := ""
	ticks = 0
	while game.flow.state in [game.flow.GATES, game.flow.LAUNCH] and game.run.stage == stage and ticks < OUT_S * hz:
		var yaw: float = game.camera.yaw
		player.source.hold = {"move": Vector2(facing.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), facing.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}
		await physics_frame
		ticks += 1
		if game.run.stage != stage or game.flow.state not in [game.flow.GATES, game.flow.LAUNCH]:
			break
		var ball: Vector3 = player.shown_position()
		if crossed < 0 and (ball - line).dot(facing) >= 0.0:
			crossed = ticks
			shut = cards.is_empty() and not gates.armed(arch)
		if card < 0 and not cards.is_empty():
			card = ticks
		if crossed < 0:
			continue
		var goals: Array = marks.targets().filter(func(target): return target["kind"] == "reward_offered")
		var way := "none"
		for goal: Dictionary in goals:
			var at: Vector3 = goal["at"]
			if card >= 0 and arches.any(func(gate: Vector3): return gate.distance_to(at) < AT_ARCH_M):
				to_arch += 1
			if (at - ball).dot(facing) > 0.0 or ball.distance_to(at) < ARRIVED_M:
				way = "onward"
			elif way == "none":
				way = "back"
		if card < 0:
			before[way] += 1
			continue
		after[way] += 1
		if way == "back" and first_back == "":
			first_back = "%.2f s after the card, ball %s, lamp %s" % [float(ticks - card) / hz, ball, goals[0]["at"]]
		# The lens looks onward here, so a lamp at the bottom edge says "behind you".
		if way == "onward" and ticks - card > GLIDE_S * hz:
			for mark: Dictionary in marks.shown():
				if mark.has("at") and not mark.has("head") and mark["dir"].y > 0.9 and game.camera.cam.global_basis.z.dot(facing) < -0.5 \
						and (goals[0]["at"] as Vector3).distance_to(ball) > ARRIVED_M:
					drawn_back += 1
	player.source.hold = {}
	print("LAMP %s: crossed %.2f s (%s), card %.2f s, out %.2f s; before the card %s, after it %s; drawn at the bottom %d" % [
		label, float(crossed) / hz, "shut" if shut else "open", float(card) / hz, float(ticks) / hz, before, after, drawn_back])
	t.check(label + ": it went through while the arch was shut and got its card", shut and card >= 0 and cards.size() == 1, str(cards))
	t.eq(label + ": after the card the lamp never stands at an arch", to_arch, 0)
	t.check(label + ": after the card it never points back", after["back"] == 0, first_back)
	t.check(label + ": after the card it leads onward", after["onward"] > 0 and after["none"] <= 2, str(after))
	t.eq(label + ": nor is it drawn as behind the ball", drawn_back, 0)


func _before(offers: Array, arch: int, mps: float) -> Vector3:
	var offer: Dictionary = offers[arch]
	var at: Vector3 = offer["at"] - offer["facing"] * maxf(BEFORE_M, mps * 0.5)
	return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
