extends RefCounted

# The Hive Warden's fight in the Pit: be the counterweight.
# Four pieces to break. The first needs one slam on a skip. For the next two its swarm sits on the skips.
# For the last the rope is gone and the cage hangs in the headframe on one bundle of props.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const OreFall := preload("res://src/combat/pit_ore_fall.gd")
const Perch := preload("res://src/combat/skip_perch.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

const DECK_LIFT := 0.05
const GRAB_HEIGHT := 5.0
const BALL_WEIGHT_UNDER := 0.1
const ENGAGE_REACH := 80.0
const CALL_REACH := 130.0
# While the Warden is awake and the ball is this near, the park's crews keep away from the hoist. Past the second
# distance they come back.
const CREWS_AWAY := 130.0
const CREWS_BACK := 170.0
const CREWS_CLEAR := 90.0
const CLEAR_EVERY := 0.5
const KILL_FORCE := 60.0
# A slam and the ball's own contact with the plate are one blow when they land this close together.
const ONE_BLOW := 0.25
const MISS_REACH := 75.0
# The window a slam opens starts to run when the ball is moving this fast again.
const GO_SPEED := 8.0
# A skip driven this hard raises a skirt of dust this wide round the ball.
const DUST_THROW := 3.0
const DUST_REACH := 7.0

const FACTS := {
	Hoist.STRUCK: "hoist_struck",
	Hoist.ARRIVED: "hoist_level",
	Hoist.NUDGED: "hoist_nudge",
	Hoist.SNAPPED: "hoist_snap",
	Hoist.CHIPPED: "hoist_prop_crack",
	Hoist.PROP_OUT: "hoist_prop_out",
	Hoist.THROUGH: "hoist_through",
}

const MISS_FACT := "hoist_miss"

var hoist: Hoist
var rig: Rig
var ore: OreFall
var perches: Array = []

var arrivals := 0
var slams := 0
var last_punch := 0.0
var _called := false
var _since_blow := INF
var _crews_held := false
var _clear_wait := 0.0


static func fits(warden) -> bool:
	return warden.spec.get("skips") is Array and not (warden.spec["skips"] as Array).is_empty()


# Asked while the Warden is set up, before flow reads the mark: the guide beacon would stand lit in the hoist's own
# ground, where it can be taken for the switch.
static func mark(warden) -> void:
	if fits(warden):
		warden.set_meta("hides_beacon", true)


func open(warden) -> void:
	var bearings: Array = warden.spec["skips"]
	hoist = Hoist.new(bearings.size())
	perches.resize(bearings.size())
	rig = Rig.new()
	_world(warden).add_child(rig)
	var deck: Vector3 = warden.home + Vector3.UP * (Hoist.LEVEL - warden.HALF_HEIGHT)
	rig.build(deck, bearings, warden.terrain, hoist, warden.fleet.ctx.terrain if warden.fleet != null else null)
	ore = OreFall.new(rig, warden)
	warden.weight = BALL_WEIGHT_UNDER
	if warden.fleet != null:
		SignalLifetime.listen(rig, warden.fleet.events().slammed, _on_slammed.bind(warden))
		rig.watch(warden.fleet.ctx.camera)
	SignalLifetime.listen(rig, warden.tree_exiting, _hold_crews.bind(warden, false))
	SignalLifetime.listen(rig, warden.tree_exiting, _on_warden_gone.bind(warden))


func offset(warden, delta: float) -> Vector3:
	hoist.step(delta)
	for event: Dictionary in hoist.drain():
		_on_event(warden, event)
	rig.pose()
	return Vector3.UP * hoist.height


func step(warden, delta: float) -> void:
	_since_blow += delta
	_read_ball(warden, delta)
	_hold_window(warden)
	_show_height(warden)
	var target = warden.target
	var away := Vector2(target.ball_position().x - rig.global_position.x, target.ball_position().z - rig.global_position.z).length()
	_called = _called or (away <= CALL_REACH and _arrived(warden) and not _rogue_holds(warden))
	# While a rogue has its fight the Warden is not announced either: one name on the screen at a time.
	warden.unannounced = not _called
	# The fight is on from the moment the job is first said, so no other job arrives in the middle of it.
	if _called:
		_wake(warden)
		_hold_crews(warden, away <= (CREWS_BACK if _crews_held else CREWS_AWAY))
		_clear_crews(warden, delta)
	ore.step(delta, _called and away <= ENGAGE_REACH, hoist.phase)


func on_chunk_lost(warden, left: int) -> void:
	hoist.lose_chunk(left)
	if left == 3:
		_seat(warden, hoist.last_skip)
	elif left == 2:
		for i in perches.size():
			_seat(warden, i)
	elif left == 1:
		for perch in perches:
			if perch != null:
				perch.leave()


# What a player should do next, as an objective id. Blank until the ball has first come near enough to see the ramps.
func job(warden) -> String:
	if not _called:
		return ""
	if hoist.phase >= Hoist.Phase.PROP:
		return "knock_prop"
	if warden.staggered():
		return "ram_warden"
	return "clear_skip" if _all_guarded() else "slam_skip"


func targets(warden) -> Array:
	if hoist.phase == Hoist.Phase.PROP:
		return [{"what": "prop", "at": rig.global_position + Vector3.UP * 2.5}] if hoist.hanging() else []
	if hoist.phase > Hoist.Phase.PROP:
		return []
	if warden.staggered():
		return [{"what": "ram", "at": warden.global_position}]
	var out := []
	for i in rig.skips.size():
		if not guarded(i) or _all_guarded():
			out.append({"what": "skip", "at": rig.crest_mark(i)})
	return out


# The skip a ball here should go for: a free one before a guarded one, then the nearer run-up.
func best_skip(ball: Vector3) -> int:
	var best := 0
	var best_cost := INF
	for i in rig.skips.size():
		var cost := ball.distance_to(rig.run_up(i)) + (1000.0 if guarded(i) and not _all_guarded() else 0.0)
		if cost < best_cost:
			best_cost = cost
			best = i
	return best


func guarded(i: int) -> bool:
	return perches[i] != null and perches[i].holds()


func _all_guarded() -> bool:
	for i in perches.size():
		if not guarded(i):
			return false
	return true


func _seat(warden, i: int) -> void:
	if warden.fleet == null or (perches[i] != null and not perches[i].alive().is_empty()):
		return
	perches[i] = warden.fleet.spawn_formation(Perch.new(warden.fleet, rig.skip_mark(i), rig.bearings[i], rig.ground), rig.skip_mark(i))
	for drone in perches[i].alive():
		drone.terrain = rig.ground


func _read_ball(warden, delta: float) -> void:
	var target = warden.target
	var ball: Vector3 = target.ball_position()
	var velocity: Vector3 = target.body().linear_velocity
	var blow: Dictionary = rig.read_blow(ball, velocity, delta)
	if not blow.is_empty():
		var i: int = blow["skip"]
		var held := guarded(i)
		if hoist.strike(i, blow["punch"], target.heft(), held) > 0.0:
			slams += 1
			last_punch = blow["punch"]
			_since_blow = 0.0
			if perches[i] != null and blow["punch"] >= Perch.SHOCK_PUNCH:
				perches[i].scatter(ball)
			if blow["punch"] >= Perch.SHOCK_PUNCH:
				ore.shake()
	if hoist.hanging() and rig.meets_prop(ball, delta):
		hoist.hit_prop(Vector2(velocity.x, velocity.z).length(), target.heft())


# A slam counts anywhere on a skip or the upper half of its ramp, at whatever speed it came in.
# One that does not count says so where it landed.
func _on_slammed(at: Vector3, _strength: float, _flatness: float, warden) -> void:
	if not is_instance_valid(warden) or hoist.phase > Hoist.Phase.SWARM or hoist.is_open():
		return
	var i := rig.slammed_skip(at)
	if i < 0 or guarded(i):
		if Vector2(at.x - rig.global_position.x, at.z - rig.global_position.z).length() <= MISS_REACH:
			rig.puff(at)
			warden.fleet.events().world_fact.emit(MISS_FACT, at)
		return
	var fresh := _since_blow > ONE_BLOW
	_since_blow = 0.0
	if not fresh:
		hoist.speed = maxf(hoist.speed, hoist.slam_speed())
		return
	hoist.strike(i, 0.0, warden.target.heft(), false, hoist.slam_speed())
	slams += 1
	ore.shake()


# One after the other: the hoist does not call into a fight that a rogue has on this floor.
func _rogue_holds(warden) -> bool:
	return warden.fleet != null and warden.fleet.ctx.root.world.rogue_holds_warden()


func _arrived(warden) -> bool:
	return warden.fleet == null or warden.fleet.ctx.flow == null or warden.fleet.ctx.flow.ball_is_low()


# A crew that was waiting for the Warden to wake stands down.
func _wake(warden) -> void:
	if warden.fleet != null and warden.fleet.ctx.flow != null:
		warden.fleet.ctx.flow.open_warden_fight()


# The fight's own drones on the skips are crowd enough: nobody else joins in.
func _hold_crews(warden, held: bool) -> void:
	if held == _crews_held or warden.fleet == null or not is_instance_valid(warden.fleet.ctx.get("root")):
		return
	_crews_held = held
	_clear_wait = 0.0
	warden.fleet.ctx.root.world.director.paused = held


# Machines that were here before, or were already on their way, go off in plain view.
func _clear_crews(warden, delta: float) -> void:
	_clear_wait -= delta
	if not _crews_held or _clear_wait > 0.0 or warden.fleet.ctx.flow == null or warden.fleet.ctx.flow.gate == null:
		return
	_clear_wait = CLEAR_EVERY
	warden.fleet.ctx.flow.gate.send_off(rig.global_position, CREWS_CLEAR)


# The Warden stays open while the ball climbs out of its own slam.
func _hold_window(warden) -> void:
	if not hoist.is_open() or hoist.hold_left <= 0.0:
		return
	var velocity: Vector3 = warden.target.body().linear_velocity
	if Vector2(velocity.x, velocity.z).length() > GO_SPEED:
		hoist.release()
	else:
		warden.open_guard(hoist.open_left)


# The skip's drop is mostly under the ball. The dust is what a player sees of it.
func _raise_dust(warden, thrown: float) -> void:
	if thrown >= DUST_THROW and warden.fleet != null and warden.fleet.combat.effects != null:
		var ball: Vector3 = warden.target.ball_position()
		warden.fleet.combat.effects.blast(Vector3(ball.x, rig.ground.height(ball.x, ball.z), ball.z), DUST_REACH)


# The guard bar is the cage's height, so a player sees every blow count.
func _show_height(warden) -> void:
	if hoist.phase < Hoist.Phase.PROP and not warden.staggered():
		warden.show_guard(hoist.height / Hoist.LEVEL)
	elif hoist.hanging():
		warden.show_guard(float(hoist.chips) / Hoist.PROP_CHIPS)
	var in_reach := hoist.phase < Hoist.Phase.PROP and hoist.height >= GRAB_HEIGHT
	if warden.harpoon_anchor != in_reach:
		if not in_reach and warden.lined_hardpoint() >= 0:
			warden.target.cut_line("shrugged")
		warden.set_harpoon_anchor(in_reach)


func _on_event(warden, event: Dictionary) -> void:
	match event["kind"]:
		Hoist.ARRIVED:
			arrivals += 1
			warden.open_guard(event["open"])
		Hoist.STRUCK:
			_raise_dust(warden, event["thrown"])
		Hoist.NUDGED:
			for perch in perches:
				if perch != null:
					perch.scatter(perch.centre)
		Hoist.THROUGH:
			rig.break_deck()
			warden.open_guard(Hoist.OPEN_MAX)
		Hoist.BOTTOM:
			_finish.call_deferred(warden)
	rig.show_event(event)
	if FACTS.has(event["kind"]) and warden.fleet != null:
		warden.fleet.events().world_fact.emit(FACTS[event["kind"]], _event_at(warden, event))
		if event["kind"] == Hoist.STRUCK:
			warden.fleet.events().world_fact.emit(OreFall.CREAK, _event_at(warden, event))


func _event_at(warden, event: Dictionary) -> Vector3:
	return rig.skip_mark(event["skip"]) if event.has("skip") else warden.global_position


func _finish(warden) -> void:
	if is_instance_valid(warden) and not warden.is_dead() and warden.fleet != null:
		warden.fleet.combat.strike(warden, "ram", KILL_FORCE)


# The iron outlives the Warden when the fight was won, and goes with the stage.
func _on_warden_gone(warden) -> void:
	ore.clear()
	if not warden.is_dead() or hoist.phase < Hoist.Phase.FALLING:
		rig.queue_free()
		return
	rig.outlive(warden)


func _world(warden) -> Node:
	return warden.world_root if warden.world_root is Node else warden.get_parent()
