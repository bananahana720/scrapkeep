# smoke: solo fixed-fps=60 timeout=900s (three clocks; the ball's path is given first, then four parks are really rolled)
extends SceneTree

# An arch in one of a park's slots takes nothing before it has been seen (RewardGates.READY_S). A ball that comes in from
# outside and goes through while it is still shut is remembered: once the bar is up it gets that arch's card, from behind
# and without losing speed, if the stick presses on or it rolls on. No card comes of steering back, grazing the
# mouth or an arch that rose around the ball, and one set of arches gives one card, in the river parks too.
# Alone it rolls each arch of four parks at one speed and clock each. All of them: --all. The given paths alone: --paths
# Planted: --plant-stick-turned, the gates read the stick the wrong way round.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const SPEEDS: Array[float] = [8.0, 12.0, 18.0, 28.0]
const IDS := ["impact_driver", "rivet_plating", "pylon_capacitor"]
const ON := Vector3.FORWARD
const NONE := Vector3.ZERO
const APART := 16.0
## Outside the mouth, and as far again as a fast ball rolls in half a second.
const BEFORE_M := 9.0
const PARKS := {"dam": 1, "flume": 2, "pit": 3, "sinkhole": 4}
## From the arches in sight to the card.
const CARD_S := 3.5
const OUT_S := 45.0

var t := T.new("arch_remembers_test")
var holder: Node3D
var game
var hz := 60
var cards: Array = []
var taken_mps := 0.0


class Slots:
	var gate_slots: Array = [-APART, 0.0, APART].map(func(x: float) -> Dictionary: return {"at": Vector2(x, 0.0), "facing": ON})


class Ground:
	var slots = Slots.new()

	func map():
		return slots

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0.0, z)


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	holder = Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	for rate in RATES:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _paths()
	holder.free()
	if not "--paths" in OS.get_cmdline_user_args():
		await _parks()
	quit(t.verdict())


# A leg is [seconds, velocity, the way the stick presses], and how fast both turn, in radians a second, if they do.
func _paths() -> void:
	for mps in SPEEDS:
		var from := Vector3(0.0, 0.0, maxf(BEFORE_M, mps * 0.5))
		await _path("%.0f m/s, forward held" % mps, from, [[3.0, ON * mps, ON]], 1)
		await _path("%.0f m/s, nothing held" % mps, from, [[3.0, ON * mps, NONE]], 1)
	var near := Vector3(0.0, 0.0, BEFORE_M)
	var through := [0.6, ON * 18.0, ON]
	await _path("steering back while it still rolls on", near, [through, [2.0, ON * 3.0, -ON]], -1)
	await _path("turning back through the shut arch", near, [through, [0.3, -ON * 40.0, -ON], [2.0, NONE, NONE]], -1)
	await _path("rolling back with nothing held", near, [through, [2.0, -ON * 0.8, NONE]], -1)
	await _path("rolling back down a slope with forward held", near, [through, [2.0, -ON * 0.8, ON]], 1)
	await _path("back between the arches and through another", Vector3(-APART, 0.0, BEFORE_M),
		[[0.6, ON * 18.0, ON], [0.5, Vector3(16.0, 0.0, 0.0), -ON], [0.7, -ON * 17.0, -ON], [0.5, Vector3(16.0, 0.0, 0.0), Vector3.RIGHT], [1.0, ON * 18.0, ON]], 1)
	await _path("through one at 20 m/s, the stick then held sideways", Vector3(-APART, 0.0, BEFORE_M), [[0.5, ON * 20.0, ON], [2.0, ON * 20.0, Vector3.RIGHT]], 0)
	# Half a circle 8 m wide behind the arches, a stretch back, and half a circle in front of them. The stick turns with it.
	var half_s := PI * 4.0 / 20.0
	for back_s: float in [0.15, 0.45]:
		await _path("through one at 20 m/s, round and into the next from the front, %.0f m back" % (back_s * 20.0), Vector3(-APART, 0.0, BEFORE_M),
			[[0.5, ON * 20.0, ON], [half_s, ON * 20.0, ON, -PI / half_s], [back_s, -ON * 20.0, -ON], [half_s, -ON * 20.0, -ON, PI / half_s], [1.0, ON * 20.0, ON]], 1)
	await _path("two arches passed while shut", Vector3(-APART, 0.0, 10.0),
		[[0.2, ON * 80.0, ON], [0.1, Vector3(80.0, 0.0, 0.0), NONE], [0.2, -ON * 80.0, -ON], [0.1, Vector3(80.0, 0.0, 0.0), NONE], [0.2, ON * 80.0, ON], [2.0, ON * 8.0, ON]], 1)
	await _path("along the arch's line", Vector3(-9.0, 0.0, 1.5), [[0.8, Vector3(18.0, 0.0, -3.0), ON], [2.0, NONE, NONE]], -1)
	await _path("over a corner of the mouth", Vector3(3.0, 0.0, 9.0), [[0.3, ON * 10.0, ON], [0.75, Vector3(6.0, 0.0, -8.0), ON], [2.0, ON * 8.0, ON]], -1)
	await _path("the arch rose around it", Vector3(0.0, 0.0, 4.0), [[3.0, ON * 18.0, ON]], -1)
	var rests := [[0.6, ON * 18.0, ON], [0.6, ON * 18.0, NONE], [5.0, NONE, NONE]]
	await _path("lying still behind it", near, rests, -1)
	await _path("lying still behind it, then pressing on", near, rests + [[0.5, ON * 2.0, ON]], 1)
	await _path("lying still behind it, then steering back", near, rests + [[0.5, -ON * 2.0, -ON], [1.0, ON * 2.0, ON]], -1)
	# Cut 4.5 m off the middle, inside the posts' margin; where the step ends is already past it.
	for late in 6:
		var slant := Vector3(14.0, 0.0, -28.0)
		var ahead := 14.0 + late * 28.0 / hz
		await _path("a crowd's steps, six ticks apart, begun %d ticks earlier" % late, Vector3(4.5 - ahead * 0.5, 0.0, ahead), [[2.0, slant, ON]], 1, 6)
	await _path("a gate placed in play", near, [[3.0, ON * 18.0, ON]], -1, 1, false)


func _path(how: String, from: Vector3, legs: Array, wanted: int, every := 1, in_slots := true) -> void:
	var gates := RewardGates.new()
	holder.add_child(gates)
	var ground := Ground.new()
	if not in_slots:
		ground.slots = null
	gates.setup(ground)
	var held := [NONE]
	gates.steers = func() -> Vector3: return -held[0] if T.plant_active("--plant-stick-turned") else held[0]
	var chosen := []
	gates.chosen.connect(func(id: String) -> void: chosen.append(id))
	var ball := from
	gates.open(IDS, from, ON)
	if not in_slots:
		ball = gates.offers[1]["at"] - gates.offers[1]["facing"] * BEFORE_M
	var turn := ON.signed_angle_to(gates.offers[1]["facing"], Vector3.UP)
	gates.step(ball)
	var ticks := 0
	var card_s := -1.0
	var up_s := -1.0
	for leg: Array in legs:
		var way: Vector3 = (leg[1] as Vector3).rotated(Vector3.UP, turn)
		held[0] = (leg[2] as Vector3).rotated(Vector3.UP, turn)
		for i in roundi(leg[0] * hz):
			await physics_frame
			ticks += 1
			ball += way / hz
			if leg.size() > 3:
				way = way.rotated(Vector3.UP, leg[3] / hz)
				held[0] = held[0].rotated(Vector3.UP, leg[3] / hz)
			if ticks % every == 0:
				gates.step(ball)
			if up_s < 0.0 and gates.is_open() and wanted >= 0 and gates.gate_state(wanted) == "ready":
				up_s = float(ticks) / hz
			if card_s < 0.0 and not chosen.is_empty():
				card_s = float(ticks) / hz
	var label := "%d Hz %s" % [hz, how]
	t.eq(label, chosen, [] if wanted < 0 else [IDS[wanted]])
	if wanted >= 0 and card_s >= 0.0 and not how.begins_with("back between") and not "round and into" in how:
		t.check(label + ": the arch had been seen, and its bar go up", card_s >= RewardGates.READY_S and up_s >= 0.0 and card_s - up_s >= RewardGates.BAR_LIFT_S - 0.001, "bar %.2f s, card %.2f s" % [up_s, card_s])
	gates.free()


func _parks() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.reward_chosen.connect(func(id: String) -> void:
		cards.append(id)
		taken_mps = game.player.state.velocity.length())
	if T.plant_active("--plant-stick-turned"):
		game.build.gates.steers = func() -> Vector3: return -game.player.held_heading()
	var all := "--all" in OS.get_cmdline_user_args()
	var n := 0
	for park: String in PARKS:
		for r in RATES.size():
			hz = RATES[r]
			Engine.physics_ticks_per_second = hz
			for arch in 3:
				for s in SPEEDS.size():
					if all or s == (arch + r) % SPEEDS.size():
						await _roll(park, arch, SPEEDS[s])
						n += 1
	t.check("every park was rolled", n >= PARKS.size() * RATES.size() * 3, str(n))
	game.free()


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
	# Some hands have two arches, others three.
	arch %= gates.offers.size()
	var facing: Vector3 = gates.offers[arch]["facing"]
	var id: String = gates.offers[arch]["part_id"]
	var line: Vector3 = gates.offers[arch]["at"]
	player.reset_to(_before(gates.offers, arch, mps), facing * mps)
	game.camera.snap(facing)
	var shut := false
	var crossed := -1
	var card := -1
	var before := 0.0
	var kept := 0.0
	ticks = 0
	while game.flow.state in [game.flow.GATES, game.flow.LAUNCH] and game.run.stage == stage and ticks < OUT_S * hz:
		var yaw: float = game.camera.yaw
		player.source.hold = {"move": Vector2(facing.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), facing.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).limit_length(1.0)}
		before = player.state.velocity.length()
		await physics_frame
		ticks += 1
		if crossed < 0 and (player.shown_position() - line).dot(facing) >= 0.0:
			crossed = ticks
			shut = cards.is_empty() and not gates.armed(arch)
		if card < 0 and not cards.is_empty():
			card = ticks
			kept = before
	player.source.hold = {}
	print("ARCH %s: crossed %.2f s (%s), card %.2f s, out %.2f s" % [label, float(crossed) / hz, "shut" if shut else "open", float(card) / hz, float(ticks) / hz])
	t.check(label + ": it went through while the arch was shut", shut)
	t.eq(label + ": one card, that arch's", cards, [id])
	t.check(label + ": soon", card >= 0 and card <= CARD_S * hz, "%.2f s" % (float(card) / hz))
	t.check(label + ": without losing speed", taken_mps > kept - 1.0, "%.1f, then %.1f m/s" % [kept, taken_mps])
	t.check(label + ": it leaves the park", game.run.stage != stage or game.flow.state == game.flow.BOSS, "%s at %s" % [game.flow.state_name(), player.shown_position()])


func _before(offers: Array, arch: int, mps: float) -> Vector3:
	var offer: Dictionary = offers[arch]
	var at: Vector3 = offer["at"] - offer["facing"] * maxf(BEFORE_M, mps * 0.5)
	return game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
