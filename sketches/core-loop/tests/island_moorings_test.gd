# smoke: timeout=600s
extends SceneTree

const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Context := preload("res://src/core/context.gd")
const Beacon := preload("res://src/core/beacon.gd")
const Events := preload("res://src/core/game_events.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Lash := preload("res://src/combat/island_lash.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")

class Bowl:
	var moved := 0

	func surface_moved() -> void:
		moved += 1

	func height(_x: float, _z: float) -> float:
		return 46.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		out.fill(46.0)
		return out

# As much of the game as the Warden asks for, round the game's own context, so that it must look where things really are.
class Flow extends Node:
	var beacon = null
	var begun := 0

	func begin_fight() -> void:
		begun += 1

	func stage() -> int:
		return 5

class World:
	var ride = null
	var contraptions := {}

# Writes down each sound, how far above the ground it came from, its pitch and how far from the ball it was.
class Ear:
	var heard: Array[Array] = []
	var ball = null

	func play_at(_kind: String, at: Vector3, _db: float, pitch: float, _bus: String, sound: String) -> bool:
		heard.append([sound, at.y - 46.0, pitch, at.distance_to(ball.shown_position()) if ball != null else 0.0])
		return true

class Stage:
	var audio := Ear.new()

class Game extends Node3D:
	var world := World.new()
	var presentation = Stage.new()

class Fleet:
	var ctx = Context.new()
	var heard := Events.new()

	# What the codex is told, in order.
	var found: Array[String] = []

	func events() -> Events:
		return heard

	func discover(id: String, _at: Vector3) -> void:
		found.append(id)
		if T.plant_active("--plant-twice"):
			found.append(id)

	func breaks() -> int:
		return found.count("warden_shatter")

# How each rope's ride sends the ball, and the order the ropes are cut in at each clock.
const HEADINGS := [8.1, -104.9, 29.2]
const ORDERS := {60: [0, 1, 2], 90: [2, 1, 0], 120: [0, 2, 1]}
const SPEED := 28.0
# A lump is at the top of the longest rope, under 330 m, in 2.2 s.
const LUMP_RUN_MPS := 150.0
const MEET_WITHIN_S := 4.5

class ErrorLog extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])

var t := T.new("island_moorings_test")
var _log := ErrorLog.new()


func _initialize() -> void:
	OS.add_logger(_log)
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _pass(hz)
	Engine.physics_ticks_per_second = rate
	_wheels()
	t.eq("nothing went wrong on the way", _log.errors, [] as Array[String])
	OS.remove_logger(_log)
	quit(t.verdict())


func _pass(hz: int) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	world.add_child(island)
	var rig = IsleRig.attach(island, _tip_shape())
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(500, 2, 500)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var still := deck.global_transform
	var player := Player.new()
	var events := Events.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var hand := Warden.new()
	world.add_child(hand)
	var bowl := Bowl.new()
	hand.setup(player, bowl, world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	var game := Game.new()
	world.add_child(game)
	var machines := _machines(game)
	game.world.contraptions[5] = machines
	var fleet := Fleet.new()
	hand.fleet = fleet
	fleet.ctx.flow = Flow.new()
	fleet.ctx.events = fleet.heard
	var beacon := Beacon.new()
	beacon.authored = false
	world.add_child(beacon)
	beacon.setup()
	beacon.place(Vector3(0, 46, 520), 20.0, 24.0)
	fleet.ctx.flow.beacon = beacon
	var circle: MeshInstance3D = beacon.ring_line()
	if not T.plant_active("--plant-lost"):
		fleet.ctx.root = game
	await physics_frame
	await physics_frame
	var driver = hand.mount_driver
	if not t.check("the Warden under the island has its own fight", driver is Islands):
		world.free()
		return
	var moorings := hand.get_node("Moorings")
	if T.plant_active("--plant-rope"):
		moorings.get_node("Braid3").hide()
	var seen := moorings.find_children("Braid*", "Node3D", false, false).filter(func(rope): return rope.visible)
	t.eq("three ropes are visible", seen.size(), 3)
	_ropes_reach(world, bowl)
	_rope_lies_low(world, bowl, hz)
	await _marks(player, hand, driver)
	await _aboard(player, hand, driver, game.world)
	_rides_reach_a_rope(driver, machines)
	hand.apply_posture_hit({"gain": 999.0, "shatter": true, "dealt": hand.max_hp})
	hand.take_damage(hand.max_hp)
	t.eq("the Warden cannot be hurt while it hangs high", hand.chunks_left(), 3)
	t.eq("and no break is told", fleet.breaks(), 0)
	var named := {}
	hand.hit_player.connect(func(_amount: float, _shove: Vector3) -> void:
		var id: String = "W09" if T.plant_active("--plant-misnamed") else hand.landed_attack
		named[id] = int(named.get(id, 0)) + 1)
	var cut := 0
	await _beside(beacon)
	t.check("the circle shows where the fight begins", circle.is_visible_in_tree())
	for i: int in ORDERS[hz]:
		await _cut(i, cut, player, hand, driver, rig, hz)
		if T.plant_active("--plant-circle"):
			beacon.place(beacon.global_position, 20.0, 24.0)
			await _beside(beacon)
		t.check("the circle is gone once a rope is cut", not circle.is_visible_in_tree())
		if T.plant_active("--plant-bowl"):
			deck.rotation.x = 0.03
		t.check("the bowl never moves", deck.global_transform == still)
		# A planted fault goes as soon as its own check has seen it, or the rolls after it fail too.
		deck.global_transform = still
		cut += 1
		_rides_reach_a_rope(driver, machines)
		if cut < 3:
			await _floor_wakes(player, hand, driver, hz)
			await _rhythm(player, driver, hz, 3.3 if cut == 2 else 2.8, game.presentation.audio)
	t.check("each blow that meets the ball carries its own name", int(named.get("W08", 0)) > 0 and named.get("W08", 0) == driver.struck.pluck
			and named.get("W09", 0) == driver.struck.ballast and not named.has(""), "%s, struck %s" % [named, driver.struck])
	t.eq("nothing is marked once the Warden falls", driver.plate_targets(hand), [])
	await _comes_down(player, hand, rig, hz)
	t.check("the Warden is gone", not is_instance_valid(hand))
	t.eq("three plates broke, each told once", fleet.breaks(), 3)
	t.near("the mountain's tip is stuck in the ground", rig.tip_point().y, 46.0 - IsleRig.STUCK_M, 0.1)
	t.near("the tip stands beside the road", absf(rig.tip_point().x), IsleRig.ASIDE_M, 0.1)
	var road := world.get_node_or_null("KeelRoad")
	t.eq("what lies on the ground is told that the road is new", bowl.moved, 1)
	if t.check("road has a collision surface", road is StaticBody3D):
		var solid: int = road.collision_layer
		if T.plant_active("--plant-road"):
			road.collision_layer = 0
		await _roll_out(player, hz)
		road.collision_layer = solid
		if T.plant_active("--plant-ghost"):
			rig.tip.collision_layer = 0
		await _roll_at_tip(player, rig, hz)
	fleet.ctx.flow.free()
	fleet.heard.free()
	world.free()
	await physics_frame


# Nowhere in the bowl is a ball out of a rope's reach, and where the lane is red one also sees a rope.
func _ropes_reach(world: Node3D, bowl: Bowl) -> void:
	var missed := []
	var unseen := []
	for string in 3:
		for k in 16:
			var at := Vector3(0, 47, 520) + Vector3.BACK.rotated(Vector3.UP, TAU * k / 16) * Islands.MEET_WITHIN
			var mark := Islands.whip_mark(world, bowl, string, at, Vector3.ZERO)
			if T.plant_active("--plant-short"):
				mark.length = 365.0
			if not mark.contains(at):
				missed.append([string + 1, at])
			if (at - Islands.FEET[string]).slide(Vector3.UP).length() > Lash.LONG_M:
				unseen.append([string + 1, at])
			mark.free()
	t.eq("each rope reaches a ball that stands anywhere in the bowl", missed, [])
	t.eq("and is drawn as far as that", unseen, [])


# One thing is asked for at a time, and there is always one: a rope from the air, a wheel from the bowl.
# The circle is drawn for a ball that comes near its line.
func _beside(beacon) -> void:
	beacon.advance(0.0, beacon.global_position + Vector3.RIGHT * beacon.radius, true)
	await physics_frame
	await physics_frame


func _marks(player: Player, hand: Warden, driver: Islands) -> void:
	player.reset_to(Vector3(-40, 100, 200), Vector3.BACK * SPEED)
	await physics_frame
	await physics_frame
	var asked: Array = driver.plate_targets(hand)
	t.eq("one mark in the air", asked.map(func(row): return row.what), ["rope"])
	t.check("it lies on the rope ahead", asked[0].at.distance_to(driver.rope_middle(0, player.shown_position().y)) < 1.0)
	player.reset_to(Vector3(40, 47, 600), Vector3.BACK * 5.0)
	await physics_frame
	await physics_frame
	asked = driver.plate_targets(hand)
	t.eq("one mark in the bowl", asked.map(func(row): return row.what), ["wheel"])
	t.eq("the nearer wheel", asked[0].at, Islands.WHEELS[0].mouth)
	t.check("a wheel is a place to go to, so its mark stays at the picture's edge", asked[0].get("go", false) and not T.plant_active("--plant-no-go"))
	player.reset_to(Vector3(150, 105, 197), Vector3(-0.6, 0.0, 0.8) * 34.0)
	await physics_frame
	await physics_frame
	t.eq("the kite's flight reaches no rope, so it is shown a wheel", driver.plate_targets(hand).map(func(row): return row.what), ["wheel"])
	# The same flight on its likeliest line: it points at the first rope from afar and still curves away from it.
	player.reset_to(Vector3(134, 108, 211), Vector3(-26.8, -4.9, 29.9))
	await physics_frame
	await physics_frame
	t.eq("not even when it points at one from afar", driver.plate_targets(hand).map(func(row): return row.what), ["wheel"])
	t.eq("the goal has a row of its own", driver.plate_reading(hand).job, "cut_rope")


# The ball sails through the rope, falls, rolls on and meets the Warden with no key touched.
func _cut(i: int, before: int, player: Player, hand: Warden, driver: Islands, rig, hz: int, height := 84.0) -> void:
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(HEADINGS[i]))
	player.reset_to(Islands.slice_at(i, height) - way * 30.0, way * SPEED + Vector3.UP * 14.0)
	var tick := 0
	var struck := []
	var snapped: Array[Vector3] = []
	var middles: Array[Vector3] = []
	var on_struck := func(_enemy: Node3D, kind: String, _force: float) -> void: struck.append(kind)
	var on_fact := func(kind: String, at: Vector3) -> void:
		if kind == Islands.ROPE_SNAPS:
			snapped.append(at)
			middles.append(driver.rope_middle(i, at.y))
	hand.fleet.heard.enemy_struck.connect(on_struck)
	hand.fleet.heard.world_fact.connect(on_fact)
	var begun: int = hand.fleet.ctx.flow.begun
	while driver.cuts() == before and tick < hz * 3:
		await physics_frame
		tick += 1
	if T.plant_active("--plant-cut-hits"):
		hand.fleet.heard.enemy_struck.emit(hand, "ram", SPEED)
	hand.fleet.heard.enemy_struck.disconnect(on_struck)
	hand.fleet.heard.world_fact.disconnect(on_fact)
	t.eq("a cut rope is no blow on the Warden", struck, [])
	t.check("it is told once, at the rope", snapped.size() == 1 and snapped[0].distance_to(middles[0]) < 0.1, str(snapped))
	t.eq("and the fight has begun with it", hand.fleet.ctx.flow.begun, begun + 1)
	var gone: Array = driver.gone
	if not t.check("rope %d parts for a ball that flies through it" % (i + 1), driver.cuts() == before + 1 and gone[i], str(gone)):
		return
	if T.plant_active("--plant-late"):
		hand.set_physics_process(false)
	t.eq("the Warden is the only mark", driver.plate_targets(hand).map(func(row): return row.what), ["ram"])
	var lean := 0.0
	var noisy := 0
	var fast := player.state.velocity.slide(Vector3.UP).length()
	tick = 0
	while driver.hits == before and tick < hz * MEET_WITHIN_S:
		fast = player.state.velocity.slide(Vector3.UP).length()
		await physics_frame
		tick += 1
		if tick <= hz * 1.6:
			lean = maxf(lean, rig.tilt_deg)
		noisy += driver.threats()
	t.check("the mountain leans while the ball is still in the air", lean > 10.0, "%.1f degrees" % lean)
	t.eq("the floor is quiet until then", noisy, 0)
	t.check("rope %d brings the Warden onto the ball's line" % (i + 1), driver.hits == before + 1,
			"%.1f s, %.0f m apart" % [float(tick) / hz, player.shown_position().distance_to(hand.global_position)])
	for k in 3:
		await physics_frame
	t.eq("each hit breaks one plate and tells it once", hand.fleet.breaks(), before + 1)
	var after := player.state.velocity.slide(Vector3.UP).length()
	t.check("the blow takes no speed", after > fast * 0.95, "%.1f to %.1f" % [fast, after])


# The tip comes down where the ball rolls. It waits for a ball that rolls another way.
func _comes_down(player: Player, hand: Warden, rig, hz: int) -> void:
	t.check("a blow that counts is never called guarded", hand.laid_open())
	var away := player.state.velocity.z < 0.0
	var tick := 0
	while rig.tip_point().y > 46.1 - IsleRig.STUCK_M and tick < hz * 12:
		await physics_frame
		tick += 1
		if away and tick == hz * 3:
			t.check("it waits for a ball that rolls away", rig.tip_point().y > 60.0)
			player.reset_to(Vector3(-60, 47, 440), Vector3(0.35, 0.0, 0.94) * SPEED)
	if T.plant_active("--plant-behind"):
		player.reset_to(Vector3(0, 47, 650), Vector3.BACK * SPEED)
	var ahead: Vector3 = rig.tip_point() - player.shown_position()
	t.check("the tip lands in front of the ball", ahead.z > 25.0 and ahead.dot(player.state.velocity) > 0.0, "%.1f s, %s ahead" % [float(tick) / hz, ahead])
	for k in hz:
		await physics_frame


func _floor_wakes(player: Player, hand: Warden, driver: Islands, hz: int) -> void:
	player.reset_to(Vector3(0, 47, 480), Vector3.BACK * 6.0)
	var most := 0
	# A blow reaches the ball the way the game's own combat passes it on.
	var blows: Array[Vector3] = []
	var pass_on := func(_amount: float, shove: Vector3) -> void:
		if T.plant_active("--plant-hop"):
			shove += Vector3.UP * 4.0
		blows.append(shove)
		player.crowd_control("knock", DamageRule.shove(player.state.velocity, shove) * hz)
	hand.hit_player.connect(pass_on)
	var rise := 0.0
	for tick in hz * 4:
		await physics_frame
		most = maxi(most, driver.threats())
		if not blows.is_empty():
			rise = maxf(rise, player.state.velocity.y)
	hand.hit_player.disconnect(pass_on)
	t.check("then the Warden strikes back", most > 0)
	t.check("a ball that does nothing is struck", not blows.is_empty())
	t.check("a blow gives the ball no push", blows.all(func(shove: Vector3) -> bool: return shove.is_zero_approx()) and rise < 0.5,
			"%s, rises with %.1f m/s" % [blows, rise])


# Nothing falls while the ball flies, nor in its first second and a half on the ground. Then rope and stone make one
# phrase of two blows, and the floor is quiet. A ball that stands gets rope after rope until it rolls again.
func _rhythm(player: Player, driver: Islands, hz: int, pause: float, ear: Ear) -> void:
	while driver.threats() > 0:
		await physics_frame
	if T.plant_active("--plant-hurry"):
		driver.between_s.assign([1.0, 1.0])
	if T.plant_active("--plant-early"):
		driver.down_s = 0.0
	if T.plant_active("--plant-shelter"):
		driver.press_s = INF
	player.reset_to(Vector3(-40, 100, 480), Vector3.BACK * SPEED)
	ear.heard.clear()
	ear.ball = player
	var roll := await _listen(player, driver, hz, 18.0, true)
	if T.plant_active("--plant-mute"):
		ear.heard.assign(ear.heard.filter(func(row: Array) -> bool: return row[0] != "zipline_snap"))
	_hears_the_stone(roll, 18.0)
	_hears_the_rope(ear, roll.kinds.count("R"))
	if not t.check("the rhythm is heard", roll.starts.size() >= 3 and roll.ends.size() >= 3 and roll.down > 0.0, str(roll)):
		return
	t.check("the first blow waits until the ball has been down for 1.5 s", roll.starts[0] - roll.down >= 1.48, str(roll))
	t.check("dust and chips fly from where the blow falls", roll.bursts > 0 and roll.astray == 0, "%d of %d thrown before they were there" % [roll.astray, roll.bursts])
	_hears_phrases(roll, driver.cuts(), pause)
	while driver.threats() > 0:
		await physics_frame
	player.reset_to(Vector3(-40, 47, 480), Vector3.ZERO)
	# He takes a ball for standing after 2 s. The shorter quiet can end before that, and then one more stone falls.
	for i in ceili(Islands.STANDS_S * hz):
		await physics_frame
	while driver.threats() > 0:
		await physics_frame
	var stand := await _listen(player, driver, hz, 15.0, false)
	t.check("standing still is no shelter", stand.kinds.length() >= 4, str(stand))
	t.check("each rope meets a ball that stands", stand.met >= stand.ends.size() and stand.met > 0, str(stand))
	t.check("no stone falls on a ball that stands", not stand.kinds.contains("S"), stand.kinds)
	var again := await _listen(player, driver, hz, 10.0, true)
	var after: Array = range(again.starts.size()).filter(func(k: int) -> bool: return again.starts[k] >= again.rolls)
	if t.check("a ball that rolls again is still fought", not after.is_empty(), str(again)):
		t.check("rolling brings the pause back", again.starts[after[0]] - again.rolls >= pause - 0.03, str(again))
		t.check("and then the start of a phrase", again.kinds[after[0]] == ("R" if driver.cuts() == 1 else "S"),
				"%d cuts, first %s of %s" % [driver.cuts(), again.kinds[after[0]], again.kinds])


# After the first cut a phrase is rope, then stone half a second after the rope has struck. After the second it is stone,
# then rope 1.8 s after the stone's start. The quiet runs from the phrase's last blow to the next phrase.
func _hears_phrases(roll: Dictionary, cuts: int, pause: float) -> void:
	var first := "R" if cuts == 1 else "S"
	var other := "S" if cuts == 1 else "R"
	var kinds: String = roll.kinds
	# The half of a phrase that was under way before the ball left the ground may come first.
	var lead := 0 if kinds.begins_with(first) else 1
	var wrong := 0
	var warned := 0
	for k in kinds.length():
		if k >= lead and kinds[k] != (first if (k - lead) % 2 == 0 else other):
			wrong += 1
		if roll.fell[k] >= 0.0 and absf(roll.fell[k] - roll.starts[k] - (1.0 if kinds[k] == "R" else 2.2)) > 0.04:
			warned += 1
	t.check("a phrase is %s, then %s" % [first, other], wrong == 0, kinds)
	t.eq("a rope warns for 1.0 s and a stone for 2.2 s", warned, 0)
	var gaps: Array[float] = []
	var quiets: Array[float] = []
	for k in range(lead, kinds.length() - 1, 2):
		if cuts == 1 and roll.fell[k] >= 0.0:
			gaps.append(roll.starts[k + 1] - roll.fell[k])
		elif cuts > 1:
			gaps.append(roll.starts[k + 1] - roll.starts[k])
		if k + 2 < kinds.length():
			quiets.append(roll.starts[k + 2] - maxf(roll.fell[k], roll.fell[k + 1]))
	var gap := 0.5 if cuts == 1 else 1.8
	t.check("the second blow of a phrase comes %.1f s after the first" % gap, gaps.size() >= 2
			and gaps.all(func(s: float) -> bool: return absf(s - gap) <= 0.05), str(gaps))
	t.check("the floor is quiet for %.1f s after a phrase" % pause, quiets.size() >= 1
			and quiets.all(func(s: float) -> bool: return s >= pause - 0.03 and s <= pause + 0.1), str(quiets))
	var three := INF
	var ends: Array = roll.ends
	for k in range(2, ends.size()):
		three = minf(three, roll.ends[k] - roll.ends[k - 2])
	t.check("at most two blows fall within 6 s", three > 6.0, "three in %.2f s" % three)


# The line of a stone is heard to part when it lets go, 76 hundredths of the way through its warning, about 9 m up.
func _hears_the_stone(roll: Dictionary, seconds: float) -> void:
	var snaps: Array = [] if T.plant_active("--plant-mute") else roll.snaps
	var due: Array = []
	# A stone that starts late in the roll may be heard or not. No other snap may be.
	var stones := 0
	for k: int in roll.starts.size():
		stones += int(roll.kinds[k] == "S")
		if roll.kinds[k] == "S" and roll.starts[k] + 1.75 < seconds:
			due.append(roll.starts[k] + 0.76 * 2.2)
	var good: bool = snaps.size() >= due.size() and snaps.size() <= stones and not due.is_empty()
	for k in due.size() if good else 0:
		good = good and absf(snaps[k][0] - due[k]) <= 0.05 and snaps[k][1] > 8.0 and snaps[k][1] < 13.0
	t.check("each stone is heard as it lets go, about 9 m up", good, "due %s, heard %s" % [due, snaps])


# It runs out, pulls tight on a higher note, and its blow is heard where it meets the ground beside the ball.
func _hears_the_rope(ear: Ear, ropes: int) -> void:
	var notes: Array = ear.heard.filter(func(row: Array) -> bool: return row[0] == "line_twang").map(func(row: Array) -> float: return row[2])
	if T.plant_active("--plant-one-note"):
		notes = notes.filter(func(note: float) -> bool: return note <= notes.min() * 1.01)
	var steps := range(1, notes.size(), 2).filter(func(k: int) -> bool: return notes[k] > notes[k - 1] * 1.4)
	# The last rope may still be in the air when the listening ends.
	t.check("each rope is heard as it runs out and again, higher, as it pulls tight", ropes > 0 and steps.size() >= ropes - 1
			and steps.size() == notes.size() / 2, "%d ropes, %s" % [ropes, notes])
	var far := 0.0
	var blows: Array = ear.heard.filter(func(row: Array) -> bool: return row[0] == "womp")
	for row: Array in blows:
		far = maxf(far, row[3] + (200.0 if T.plant_active("--plant-far") else 0.0))
	t.check("each blow is heard near the ball", not blows.is_empty() and far < 40.0, "%d blows, up to %.0f m away" % [blows.size(), far])


# A rope on the ground is something to jump over. It never stands higher than its blow reaches, it is there long before
# the blow, and it goes from one moment to the next without a jump, also when it is called back.
func _rope_lies_low(world: Node3D, bowl: Bowl, hz: int) -> void:
	var lash := Lash.new()
	world.add_child(lash)
	if T.plant_active("--plant-high"):
		lash.hop_m = 13.0
	var foot: Vector3 = Islands.FEET[1]
	var mark := Islands.whip_mark(world, bowl, 1, Vector3(0, 47, 520), Vector3.ZERO)
	for called_at: float in [INF, 0.3]:
		lash.throw(foot, mark.dir, bowl, Islands.PLUCK_WARN)
		var highest := 0.0
		var leap := 0.0
		var seen := 0.0
		var was := {}
		var paint := lash.material_override as ShaderMaterial
		for tick in hz * 2:
			if float(tick) / hz >= called_at:
				lash.call_back()
			lash.advance(1.0 / hz)
			if not lash.visible:
				break
			highest = maxf(highest, lash.top_m)
			var now := {}
			for key: String in ["slack", "run_out"]:
				now[key] = float(paint.get_shader_parameter(key))
				if T.plant_active("--plant-swap") and lash.age() > Islands.PLUCK_WARN - 0.1:
					now[key] = 0.0
				if was.has(key):
					leap = maxf(leap, absf(now[key] - was[key]) * hz)
			was = now
			seen += float(now.run_out >= 0.99 and lash.age() < Islands.PLUCK_WARN) / hz
		var what := "a rope called back" if called_at < INF else "a rope"
		t.check("%s never stands higher than its blow reaches" % what, highest > 1.0 and highest <= mark.reach_up, "%.1f m" % highest)
		t.check("%s moves without a jump" % what, leap < 10.0, "%.0f of its way in a second" % leap)
		t.check("%s is gone in the end" % what, not lash.visible)
		if called_at == INF:
			t.check("a rope lies there in full for 0.4 s before the blow", seen >= 0.4, "%.2f s" % seen)
	mark.free()
	lash.free()


# When each blow was announced and fell, "R" or "S" for each, when each stone's line was heard, when the ball came down, and since when it has rolled for
# a second. It rolls in a ring of about 40 m round the middle of the bowl, or it brakes.
func _listen(player: Player, driver: Islands, hz: int, seconds: float, rolling: bool) -> Dictionary:
	var out := {"starts": [], "ends": [], "fell": [], "snaps": [], "kinds": "", "down": -1.0, "rolls": INF, "bursts": 0, "astray": 0, "met": 0}
	var ropes: int = driver.plucks
	var stones: int = driver.stones
	var met: int = driver.struck.pluck
	var starts: Array = out.starts
	var ends: Array = out.ends
	var fell: Array = out.fell
	# The marks on the ground, each with the place of its start in the lists.
	var live := {}
	for mark: Node3D in driver.marks():
		live[mark.get_instance_id()] = -1
	var ear: Ear = player.get_parent().find_children("*", "Node3D", false, false).filter(func(node: Node) -> bool: return node is Game)[0].presentation.audio
	var heard := ear.heard.size()
	var fast := 0
	var dust: Array = driver.view().find_children("*", "CPUParticles3D", true, false)
	var stood: Array = dust.map(func(part: Node3D) -> Vector3: return part.global_position)
	var threw: Array = dust.map(func(part: CPUParticles3D) -> bool: return part.emitting)
	player.source.hold = {"move": Vector2(0, 1)} if rolling else {"brake_held": true}
	for tick in ceili(seconds * hz):
		if T.plant_active("--plant-ropes"):
			driver.ropes_running = 0
		player.drive_basis = Basis.looking_at((player.shown_position() - Vector3(0, 0, 520)).slide(Vector3.UP).normalized().rotated(Vector3.UP, 1.75))
		await physics_frame
		var now := float(tick) / hz
		if out.down < 0.0 and player.state.grounded:
			out.down = now
		fast = fast + 1 if player.state.velocity.slide(Vector3.UP).length() > 8.0 else 0
		if fast >= hz and out.rolls == INF:
			out.rolls = now
		var lying: Array = driver.marks().map(func(mark: Node3D) -> int: return mark.get_instance_id())
		# Every blow falls on its own, also while the other still hangs.
		for id: int in live.keys():
			if not id in lying:
				if live[id] >= 0:
					out.fell[live[id]] = now
					ends.append(now)
				var _erased := live.erase(id)
		for id: int in lying:
			if not id in live:
				live[id] = out.starts.size()
		for row: Array in ear.heard.slice(heard):
			if row[0] == "zipline_snap":
				out.snaps.append([now, row[1]])
		heard = ear.heard.size()
		if driver.plucks > ropes or driver.stones > stones:
			starts.append(now)
			fell.append(-1.0)
			out.kinds += "R" if driver.plucks > ropes else "S"
			ropes = driver.plucks
			stones = driver.stones
		for i in dust.size():
			var part: CPUParticles3D = dust[i]
			# The lump's own dust goes up the rope with it, so it may move one tick's run and no more. It is no blow's.
			var sheds := String(part.name).begins_with("Shed")
			if T.plant_active("--plant-dust") and not sheds and part.global_position != stood[i]:
				part.emitting = true
			if part.emitting and not threw[i]:
				out.bursts += int(not sheds)
				var run := LUMP_RUN_MPS / hz if sheds else 0.0
				out.astray += int(part.global_position.distance_to(stood[i]) > run)
			stood[i] = part.global_position
			threw[i] = part.emitting
	player.source.hold = {}
	out.met = driver.struck.pluck - met
	return out


# A pilot on a wheel's ride is already told which rope it leads to.
func _aboard(player: Player, hand: Warden, driver: Islands, game_world: World) -> void:
	var wheel: Dictionary = Islands.WHEELS[1]
	player.reset_to(wheel.mouth, Vector3.ZERO)
	game_world.ride = RefCounted.new()
	await physics_frame
	await physics_frame
	game_world.ride = null
	var asked: Array = driver.plate_targets(hand)
	t.eq("on the west wheel the mark goes to its rope", asked.map(func(row): return [row.what, row.at.distance_to(driver.rope_middle(2, player.shown_position().y)) < 1.0]), [["rope", true]])
	player.reset_to(Vector3(40, 47, 600), Vector3.BACK * 5.0)
	await physics_frame
	await physics_frame


# Nobody is sent on a ride without a rope at its end: each wheel that takes the ball ends where a rope that still stands
# is marked for a ball that flies on.
func _rides_reach_a_rope(driver: Islands, machines: Contraptions) -> void:
	if driver.cuts() == Islands.FEET.size():
		return
	var running := 0
	for wheel: Dictionary in Islands.WHEELS:
		var at: Vector3 = wheel.mouth
		var way := Vector3.ZERO
		for hop in 6:
			var ride = _ride_from(machines, at)
			if ride == null:
				break
			at = ride.cable_to
			way = ride.cable_to - ride.cable_from
		if way == Vector3.ZERO:
			continue
		running += 1
		var rope := _rope_for(driver, at, way)
		var _a := t.check("with %s cut the ride from %s ends at a rope that stands" % [driver.gone, wheel.first], rope >= 0 and not driver.gone[rope], "ends at %s" % at)
	var _b := t.check("with %s cut a wheel runs" % [driver.gone], running > 0)


func _rope_for(driver: Islands, at: Vector3, way: Vector3) -> int:
	var asked := Islands.new()
	asked.gone.assign(driver.gone)
	return asked.rope_called(at, way.normalized() * 30.0)


# The wheels of the real park: those that lead to a rope run, and the fork points at one rope.
func _wheels() -> void:
	var machines := _machines(root)
	var driver := Islands.new()
	for case: Array in [[[false, false, false], true, true], [[true, false, true], true, false], [[false, true, false], false, true],
			[[true, true, false], false, true], [[true, true, true], true, true]]:
		driver.gone.assign(case[0])
		driver.run_cables(machines)
		if T.plant_active("--plant-wheel"):
			machines.stand_still("bullwheel_east_1", false)
		t.eq("the east wheel with %s" % [case[0]], _takes(machines, Islands.WHEELS[0].mouth), case[1])
		t.eq("the west wheel with %s" % [case[0]], _takes(machines, Islands.WHEELS[1].mouth), case[2])
	machines.stand_still("bullwheel_east_1", true)
	machines.reset()
	var _a := t.check("a new try starts with running wheels", _takes(machines, Islands.WHEELS[0].mouth))
	machines.get_parent().free()


# The real park's machines, in a space of their own, so that no ball of this test meets their masts.
func _machines(parent: Node) -> Contraptions:
	var aside := SubViewport.new()
	aside.own_world_3d = true
	parent.add_child(aside)
	var machines := Contraptions.new()
	aside.add_child(machines)
	machines.setup(ParkMap.new("res://src/world/park/park_islands.json"),
			func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, 46.0 + lift, z), 24.0, 26.0)
	return machines


func _takes(machines: Contraptions, mouth: Vector3) -> bool:
	return _ride_from(machines, mouth) != null


# Rolls a ball through the hoop of each cable that starts here, the way that cable runs, until one takes it.
func _ride_from(machines: Contraptions, mouth: Vector3):
	for cable: Dictionary in machines.cables:
		var from: Vector3 = cable["from"]
		if from.distance_to(mouth) > float(cable["spec"]["radius"]):
			continue
		var way := ((cable["to"] as Vector3) - from).slide(Vector3.UP).normalized()
		for k in 8:
			machines.step(1.0, Vector3(0, 900, 0), Vector3.ZERO, null, false)
		for along: float in [-0.1, 0.1]:
			for row: Dictionary in machines.step(0.01, from + way * along, way * 20.0, null, false):
				if row.kind == "ride":
					return row.ride
	return null


func _roll_out(player: Player, hz: int) -> void:
	player.reset_to(Vector3(0, 47.1, 450), Vector3.BACK * 18.0)
	player.drive_basis = Basis.looking_at(Vector3.BACK)
	player.source.hold = {"move": Vector2(0, 1)}
	var high := 0.0
	var slowest := INF
	var at := player.shown_position()
	for tick in hz * 18:
		await physics_frame
		at = player.shown_position()
		high = maxf(high, at.y)
		slowest = minf(slowest, player.state.velocity.z)
		if at.z >= 660.0 or at.z < 430.0:
			break
	t.check("roll over the crest to the gate without a stop", high >= 46.0 + IsleRig.ROAD_RISE_M + 0.8 and at.z >= 660.0 and absf(at.x) < 10.0 and slowest > 0.0,
			"peak %.2f, low speed %.2f, exit %s" % [high, slowest, at])


# The same cone as the collision model of the mountain's tip.
func _tip_shape() -> CollisionShape3D:
	var cone := PackedVector3Array([IsleRig.TIP_LOCAL])
	for k in 12:
		cone.append(Vector3(0, -69, 20.8).rotated(Vector3.UP, TAU * k / 12))
	var out := CollisionShape3D.new()
	out.shape = ConvexPolygonShape3D.new()
	out.shape.points = cone
	return out


# Straight at the standing mountain, fast enough to get over the stones round it.
func _roll_at_tip(player: Player, rig, hz: int) -> void:
	var foot: Vector3 = rig.tip_point()
	player.source.hold = {}
	player.reset_to(Vector3(foot.x, 47.1, foot.z - 30.0), Vector3.BACK * 26.0)
	var closest := INF
	for tick in hz * 6:
		await physics_frame
		closest = minf(closest, (player.shown_position() - foot).slide(Vector3.UP).length())
	var left := (player.shown_position() - foot).slide(Vector3.UP).length()
	t.check("nobody rolls through the mountain's tip", closest > 2.5, "%.2f m from its middle" % closest)
	t.check("and the ball comes away from it", left > 8.0, "%.2f m after 6 s" % left)
