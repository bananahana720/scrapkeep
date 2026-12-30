extends SceneTree

# A machine that calls out unseen gets one red spike beside the ball. It points at the machine, goes with it, and is gone
# with it, also in a big fight, where a dead machine is not freed but kept for the next one. At its end it carries the badge
# of that machine, the one the player knows from its hits. While a hit closes in on a slow ball from
# that side, its own or another's, only the wedge of the hit speaks for the side. It never stands on the way out.
# `--plant-stays` leaves the spike where the machine stood when it called, `--plant-kept` hides the death of a kept machine from it,
# `--plant-over` draws it over the hit of another machine from its side
# and on the way out.
# PLANT --plant-stays -> [it goes behind the ball with the machine]
# PLANT --plant-kept -> [it is gone when its machine dies and is kept]
# PLANT --plant-over -> [another machine's hit from its side: only the hit shows], [a little further off it does not flicker back], [no spike on the way out], [the strike it rolls through comes from the caller's side: no spike], [the way out of that strike leads to the caller: no spike], [from every side: no spike with the strike or the way out], [a blow from the caller's side: only its badge]

const StopRing := preload("res://src/ui/stop_ring.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const HurtMark := preload("res://src/ui/hurt_mark.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const T := preload("res://tests/support/t.gd")
const BALL := Vector3(0.0, 1.0, 0.0)
const PITCH := -0.30


class Events:
	signal world_fact(kind: String, at: Vector3)
	signal player_blow(blow: Dictionary)


class Flow:
	func in_play() -> bool:
		return true


class View:
	var cam: Camera3D


class Ball:
	func shown_position() -> Vector3:
		return BALL


class Machine extends Node3D:
	signal died(at: Vector3, value: int)
	var kind := "lobber"


# A boss part is among the enemies too, and never tells that it died.
class BossPart extends Node3D:
	var kind := "brindle_hull"


class Run:
	var stage := 1

	func took_last_health() -> bool:
		return false


class Build:
	func shell_reach() -> float:
		return 1.0


class Fight:
	var out := Vector3.ZERO

	func open_way() -> Vector3:
		return out


class Stand:
	var combat := Fight.new()
	var run := Run.new()
	var build := Build.new()
	var events := Events.new()
	var flow := Flow.new()
	var camera := View.new()
	var player := Ball.new()


var t := T.new("unseen_spike_test")
var game := Stand.new()
var ring: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game.camera.cam = Camera3D.new()
	root.add_child(game.camera.cam)
	game.camera.cam.look_at_from_position(Vector3(0.0, 5.0, 10.0), BALL)
	ring = StopRing.new()
	@warning_ignore("unsafe_method_access")
	ring.setup(game)
	root.add_child(ring)
	var machine := _machine(Vector3(-20.0, 1.0, 0.0))
	@warning_ignore("return_value_discarded")
	_machine(Vector3(20.0, 1.0, 0.0))
	game.events.world_fact.emit(StopRing.CALL_FACT, machine.global_position)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("one spike", ring.wedges.size(), 1)
	@warning_ignore("return_value_discarded", "unsafe_property_access")
	t.check("to the left, where it stands", ring.wedges[0].dir.x < -0.99, str(ring.wedges[0].dir))
	if not T.plant_active("--plant-stays"):
		machine.global_position = Vector3(0.0, 1.0, 20.0)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_property_access")
	t.check("it goes behind the ball with the machine", ring.wedges[0].dir.y > 0.99, str(ring.wedges[0].dir))
	var points := StopRing.spike(Vector2.ZERO, Vector2.RIGHT, StopRing.SPIKE_LENGTH, StopRing.SPIKE_HALF, StopRing.SPIKE_NOTCH)
	@warning_ignore("return_value_discarded")
	t.check("the tip lies away from the ball, and it is far longer than wide",
		points[0].x == StopRing.SPIKE_LENGTH and points[0].x > 2.5 * points[1].distance_to(points[3]), str(points))

	LandingBook.watch(BALL, 0.0, true, 1)
	LandingBook.claim(machine, 0.5)
	await physics_frame
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("its own hit closes in: one mark for one machine", ring.wedges.map(func(wedge: Dictionary) -> bool: return wedge.has("left")), [false])
	LandingBook.watch(BALL, LandingBook.GO_SPEED, false, 1)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("the ball rolls off, the spike is back", ring.wedges.map(func(wedge: Dictionary) -> bool: return wedge.has("left")), [true])
	@warning_ignore("return_value_discarded", "unsafe_property_access")
	t.eq("it carries the badge of that machine", ring.wedges[0].foe, "lobber")
	@warning_ignore("return_value_discarded")
	t.check("at its outer end, not on it", StopRing.badge_ahead() > points[0].x + StopRing.BADGE * 0.5, str(StopRing.badge_ahead()))
	@warning_ignore("return_value_discarded")
	t.check("it begins beyond the arrowheads of the way out", StopRing.SPIKE_GAP >= DangerMark.ARROW * 4.0, str(StopRing.SPIKE_GAP))
	_rooms_cover_it()
	machine.free()
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("it is gone with the machine", ring.wedges.size(), 0)
	var kept := _machine(Vector3(0.0, 1.0, 30.0))
	game.events.world_fact.emit(StopRing.CALL_FACT, kept.global_position)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("another one calls", ring.wedges.size(), 1)
	kept.set_block_signals(T.plant_active("--plant-kept"))
	kept.died.emit(kept.global_position, 0)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("it is gone when its machine dies and is kept", ring.wedges.size(), 0)
	kept.free()
	await _beside_a_hit()
	var part := BossPart.new()
	part.add_to_group("enemy")
	root.add_child(part)
	part.global_position = Vector3(0.0, 1.0, 40.0)
	game.events.world_fact.emit(StopRing.CALL_FACT, part.global_position)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("a call beside a boss part shows too", ring.wedges.size(), 1)
	quit(t.verdict())


# Where the other signs go out of its way there is the blade and the badge, all of it.
func _rooms_cover_it() -> void:
	@warning_ignore("unsafe_method_access")
	var rooms: Array[Rect2] = ring.rooms()
	@warning_ignore("unsafe_method_access")
	var at: Dictionary = ring.screen_place()
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	var foot: Vector2 = ring.on_ring(at.centre, ring.wedges[0].dir, at.radius + StopRing.SPIKE_GAP * at.scale_px)
	var dir: Vector2 = foot.direction_to(at.centre) * -1.0
	var missed := []
	for point in StopRing.spike(foot, dir, StopRing.SPIKE_LENGTH * at.scale_px, StopRing.SPIKE_HALF * at.scale_px, StopRing.SPIKE_NOTCH * at.scale_px):
		if not rooms.any(func(room: Rect2) -> bool: return room.has_point(point)):
			missed.append(point)
	var badge: Vector2 = foot + dir * StopRing.badge_ahead() * at.scale_px
	@warning_ignore("return_value_discarded")
	t.eq("the other signs hear of its blade", [rooms.size(), missed], [2, []])
	@warning_ignore("return_value_discarded")
	t.check("and of its badge", rooms.size() == 2 and rooms[1].grow(-StopRing.BADGE * 0.4 * at.scale_px).has_point(badge), "%s, badge %s" % [rooms, badge])


# Another machine strikes a slow ball from the caller's side, then the caller has gone round to the other side.
func _beside_a_hit() -> void:
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	var spikes := func() -> int: return ring.wedges.filter(func(wedge: Dictionary) -> bool: return wedge.has("left")).size()
	var striker := _machine(Vector3(0.0, 1.0, -15.0))
	var caller := _machine(Vector3(5.0, 1.0, -30.0))
	var farther := _machine(Vector3(5.0, 1.0, -30.6))
	farther.kind = "chaser"
	if T.plant_active("--plant-over"):
		@warning_ignore("unsafe_property_access")
		ring.same_side = Vector2(2.0, 2.0)
	LandingBook.watch(BALL, 0.0, true, 1)
	LandingBook.claim(striker, 0.5)
	game.events.world_fact.emit(StopRing.CALL_FACT, caller.global_position)
	await physics_frame
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("another machine's hit from its side: only the hit shows", [ring.wedges.size(), spikes.call()], [1, 0])
	caller.global_position = Vector3(15.5, 1.0, -30.0)
	await _drawn()
	@warning_ignore("return_value_discarded")
	t.eq("a little further off it does not flicker back", spikes.call(), 0)
	caller.global_position = Vector3(30.0, 1.0, 0.0)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
	t.eq("from another side both show", [ring.wedges.size(), spikes.call()], [2, 1])
	game.combat.out = Vector3(1.0, 0.0, 0.1)
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_property_access")
	t.eq("no spike on the way out", [ring.way.x > 0.9, spikes.call()], [true, 0])
	game.combat.out = Vector3(-1.0, 0.0, 0.0)
	await _drawn()
	@warning_ignore("return_value_discarded")
	t.eq("the way out is elsewhere, the spike is back", spikes.call(), 1)
	game.combat.out = Vector3.ZERO
	await _drawn()
	@warning_ignore("return_value_discarded", "unsafe_property_access")
	t.eq("of two that stand together the nearer one gives the badge", ring.wedges[-1].foe, "lobber")
	await _beside_the_rolling_mark(caller, spikes)
	await _beside_the_last_hit(caller, spikes)
	LandingBook.watch(BALL, LandingBook.GO_SPEED, false, 1)
	for machine: Machine in [striker, caller, farther]:
		machine.free()
	await _drawn()


# A ball that rolls through a marked strike has the danger mark instead of the ring's own wedges.
func _beside_the_rolling_mark(caller: Machine, spikes: Callable) -> void:
	LandingBook.watch(BALL, LandingBook.GO_SPEED, false, 1)
	var mark := DangerMark.new()
	var over := []
	var alone := 0
	root.add_child(mark)
	@warning_ignore("unsafe_property_access")
	ring.beside = [mark]
	mark.show_run(0.3)
	for row: Array in [["the strike it rolls through comes from the caller's side: no spike", caller.global_position, Vector3.FORWARD, 0],
			["the way out of that strike leads to the caller: no spike", Vector3(0.0, 1.0, -8.0), Vector3.RIGHT, 0],
			["strike and way out are elsewhere: the spike shows", Vector3(0.0, 1.0, -8.0), Vector3.LEFT, 1]]:
		mark.visible = true
		mark.aim(game.camera.cam, BALL, {"source": row[1], "dir": row[2]})
		await _drawn()
		@warning_ignore("return_value_discarded")
		t.eq(row[0], [mark.sides().size(), spikes.call()], [2, row[3]])
		mark.visible = false
		await _drawn()
		@warning_ignore("return_value_discarded")
		t.eq("%s, and with that mark gone it shows" % row[0], spikes.call(), 1)
	# The game's own pitch, where the two marks draw one bearing up to 28 degrees apart.
	var flat := Vector3(0.0, 0.0, 10.0).rotated(Vector3.RIGHT, PITCH)
	game.camera.cam.look_at_from_position(BALL + flat, BALL)
	for bearing in range(0, 360, 10):
		var there := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(bearing)) * 20.0
		caller.global_position = BALL + there
		mark.visible = false
		game.events.world_fact.emit(StopRing.CALL_FACT, caller.global_position)
		await _drawn()
		alone += int(spikes.call() > 0)
		mark.visible = true
		for row: Array in [["strike", BALL + there * 0.4, -there.normalized()], ["way out", BALL - there * 0.4, there.normalized()]]:
			# A little beside it counts too.
			var shows := false
			for off: float in [-20.0, 0.0, 20.0]:
				var turn := deg_to_rad(off)
				@warning_ignore("unsafe_method_access")
				mark.aim(game.camera.cam, BALL, {"source": BALL + (row[1] - BALL).rotated(Vector3.UP, turn), "dir": row[2].rotated(Vector3.UP, turn)})
				await process_frame
				await process_frame
				shows = shows or spikes.call() > 0
			if shows:
				over.append("%s at %d degrees" % [row[0], bearing])
	@warning_ignore("return_value_discarded")
	t.eq("from every side: no spike with the strike or the way out", over, [])
	@warning_ignore("return_value_discarded")
	t.eq("from every side: without them there is one", alone, 36)
	@warning_ignore("unsafe_property_access")
	ring.beside = []
	mark.free()


# What just hit from the caller's side has its badge there, and the spike comes back when that is gone.
func _beside_the_last_hit(caller: Machine, spikes: Callable) -> void:
	var hurt := HurtMark.new()
	root.add_child(hurt)
	hurt.setup(game)
	@warning_ignore("unsafe_property_access")
	ring.beside = [hurt]
	caller.global_position = Vector3(0.0, 1.0, 20.0)
	for row: Array in [["a blow from the caller's side: only its badge", Vector3(1.0, 1.0, 9.0), 0], ["a blow from another side: both show", Vector3(9.0, 1.0, 0.0), 1]]:
		hurt.clear()
		game.events.player_blow.emit({"source": "chaser", "hull": 10.0, "side": row[1]})
		game.events.world_fact.emit(StopRing.CALL_FACT, caller.global_position)
		await _drawn()
		@warning_ignore("return_value_discarded")
		t.eq(row[0], [hurt.shown(), mini(spikes.call(), 1)], [true, row[2]])
	@warning_ignore("unsafe_property_access")
	ring.beside = []
	hurt.free()


func _machine(at: Vector3) -> Machine:
	var body := Machine.new()
	body.add_to_group("enemy")
	root.add_child(body)
	body.global_position = at
	return body


func _drawn() -> void:
	await process_frame
	await process_frame
