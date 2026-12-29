extends RefCounted

# The Hive Warden's fight in the Pit: be the counterweight.
# Four pieces to break. The stage's row says how the first goes: by one slam on a skip, or by a ram on the cage that hangs
# outside, and then the second needs that slam. After it the swarm sits on the skips.
# For the last the rope is gone and the cage hangs in the headframe on one bundle of props.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const OreFall := preload("res://src/combat/pit_ore_fall.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Posture := preload("res://src/combat/pit_posture.gd")
const Perch := preload("res://src/combat/skip_perch.gd")
const CageOut := preload("res://src/combat/pit_cage_out.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Mark := preload("res://src/combat/pit_mark.gd")
const Augments := preload("res://src/movement/augments.gd")
const Lesson := preload("res://src/combat/pit_lesson.gd")
const Objectives := preload("res://src/core/objectives.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

const GRAB_HEIGHT := 5.0
const BALL_WEIGHT_UNDER := 0.1
const ENGAGE_REACH := 80.0
# He says what to do from this near on, asleep or not, and while he sleeps no longer once the ball is past the second distance.
const CALL_REACH := 130.0
const CALL_LEAVE := 170.0
# A lift this near the hoist lies among the skips and would be slammed for one.
const LIFTS_STILL := 60.0
# While the Warden is awake and the ball is this near, the park's crews keep away from the hoist. Past the second
# distance they come back.
const CREWS_AWAY := 130.0
const CREWS_BACK := 170.0
const CREWS_CLEAR := 90.0
const CLEAR_EVERY := 0.5
const KILL_FORCE := 60.0
# He stops this far over a ball that is under him.
const OVER_BALL := 0.6
# The last blow throws him into the line the ball rolls in, so far ahead of where it will be by then, and no further beside it
# than the iron and the ramps make him. The first of each is best.
const LANDS_AHEAD := [5.0, 7.0, 9.0, 12.0, 15.0, 19.0, 23.0, 28.0]
const LANDS_BESIDE := [0.0, 2.5, -2.5, 5.0, -5.0, 8.0, -8.0, 11.0, -11.0, 15.0, -15.0, 20.0, -20.0, 26.0, -26.0]
const LANDS_IN := [1.0, 0.8, 0.65]
# Left to itself the ball makes this share of its way within that second.
const ROLLS_ON := 0.9
# So much room he needs where he lies, and so much on his way out between the iron. So far out his way bends.
const LANDS_ROOM := 4.0
const FLIES_ROOM := 2.0
const BENDS_AT := [20.0, 30.0]
const LANDS_CLEAR := 5.0
# He is down on the ground at this share of the way and slides on from there, toppling over this far.
const DOWN_AT := 0.6
const LANDS_SOON := Vector2(0.68, 0.85)
const FAR_BALL := 20.0
const TOPPLES := 1.1
const LIES_UP := 1.5
const EYE_BACK := 11.0
const EYE_UP := 5.0
const HIDDEN := 15.0
# So far to the side of the middle of the picture he is still well inside it.
const EDGE := 0.55
# He can be struck from this share of that way on, by the ball or by any blow.
const STRUCK_FROM := Hoist.MEETS_FROM
# He is put in his place first and is solid from this step on: a solid that is put somewhere strikes what lies on its way.
const SOLID_FROM := 3
# A slam and the ball's own contact with the plate are one blow when they land this close together.
const ONE_BLOW := 0.25
# The ball has this long on the ramp after its slam before a rock may come down there.
const PLATE_SAFE := 2.5
const MISS_REACH := 75.0
# A ball in the air at the prop may be on its way into a slam. Its touch waits for that until it has been low this long.
const LOW := 1.7
const LANDED := 0.1
# The window a slam opens starts to run when the ball is moving this fast again.
const GO_SPEED := 8.0
# A ball already on its way to him is waited for: the window stays open for one that meets him this soon, and passes this
# near him, at a speed that is a ram.
const WAITS_FOR := 0.6
const WAITS_NEAR := 4.0
const WAITS_LAST := 0.1
# A ball that has not made for the place with the sign for this long may be aimed at again. It makes for it at
# GO_SPEED or more, this straight.
const DAWDLES := 3.0
const MAKES_FOR := 0.7
# A skip driven this hard raises a skirt of dust this wide round the ball.
const DUST_THROW := 3.0
const DUST_REACH := 7.0

const FACTS := {
	Hoist.ARRIVED: "hoist_level",
	Hoist.NUDGED: "hoist_nudge",
	Hoist.SNAPPED: "hoist_snap",
	Hoist.CHIPPED: "hoist_prop_crack",
	Hoist.PROP_OUT: "hoist_prop_out",
	Hoist.THROUGH: "hoist_through",
}

# Thrown out he comes down with a clank, and the great crash is that of his breaking.
const THROWN_FACTS := {Hoist.THROUGH: "hoist_level", Hoist.BOTTOM: "hoist_through"}
const MISS_FACT := "hoist_miss"
# A ram on the cage outside has one of these and nothing beside it.
const CAGE_FACTS := {CageOut.DULL: "hoist_cage_dull", CageOut.RUNG: "hoist_cage_rung"}
# The cage starts up, starts down, and is at rest again. Every start has one rest after it.
const HAULED_FACT := "hoist_cage_hauled"
const DOWN_FACT := "hoist_cage_down"
const STOPPED_FACT := "hoist_cage_stopped"
const MOVES := 0.0001
# A blow this near the cage outside that did not count leads to it. The slam that a ram ends in belongs to the ram.
const CAGE_MISS := 45.0
const CAGE_SAME := 25.0
const CAGE_BLOW := 1.0
# The crews round the cage outside go off too.
const CAGE_CLEAR := 60.0
# Every pass at a skip is answered at its gantry: a deep stroke, a dull one, or a tap.
const ANSWERS := {
	Hoist.COUNTED: "hoist_struck",
	Hoist.WEAK: "hoist_weak",
	Hoist.NOTHING: "hoist_tap",
}
# A weak answer waits this long for the slam that a ball's contact may be the start of.
const SLAM_MAY_COME := 0.05
# From this height on the machine is up to be struck. A ram or a shot that takes no piece of it is answered: the first of
# each in every lift, later rams once in so many seconds, later shots not at all.
const RAISED_FROM := 1.0
const REFUSE_EVERY := 2.0
# Shots at the sleeping Warden are answered no oftener than this.
const ASLEEP_EVERY := 5.0
# A ball that comes to his cage slower than this has only rolled down the dish: it stood near and wants nothing of him.
const RAM_SPEED := CageOut.HARD
# One pass has one answer, however often the ball bounces on the skip. Only one that counts still comes after it.
const ONE_PASS := 1.5
# A hard ram on the right ramp counts half: it jolts, and this many of them wake him as a slam does.
const RAMS_WAKE := 3
# A blow where nothing can be won sends the eye to the right ramp, no oftener than this.
const WRONG_EVERY := 3.0
# So long without a hit on the right ramp and its lamp and its sign call louder.
const HELP_AFTER := 20.0
const LOUDER := 1.45
const SIGN_SIZE := 1.15
# A blow that counts fills a mark on the sign it was struck at. The sign jumps once and stays there this long to be read.
const COUNT_SHOWN := 0.7
const COUNT_JUMPS := 0.6
const COUNT_JUMP_S := 0.35
# Until the player's first slam that counts no ore falls, but for no longer than this.
const NO_ORE := 60.0
# After the ram on the cage outside the player knows what the fight is, and it falls this soon, beside the ramps.
const NO_ORE_CAGE := 4.0
# So soon once the ramp has been shown, and as far out as that cage hung.
const FIRST_ORE := 1.5
const ORE_REACH := 110.0
# What `hoist_first_step` in the stage's row says when the first step is a ram on the hanging cage and not a slam.
const RAM_CAGE := "ram_cage"
# Something has to stand between the ball and the timbers this long before the sign leads round it.
const BARRED := 0.2
# On a Warden whose fight wants something else first: no key is shown on him.
const ONE_SIGN := "one_sign"
const RAM := "ram"
const SHOT := "shot"
const CONTACT := ["ram", "slam", "stomp"]
# Where the park's list of what this run has done says that he is awake, so that Continue finds him so.
const WOKEN := "warden_awake"

# The crew that would sit on his skips is beaten, or the player holds his brake.
const NO_CREW := "no_crew"
const HE_SLIPS := "he_slips"

var hoist: Hoist
var rig: Rig
var ore: OreFall
var perches: Array = []
var mark_on := Mark.new()
var lesson := Lesson.new()

# The first step is a ram on the cage. The stage's row says so.
var cage_first := false
# The sign says what to do and it is not at him: no hook, no key and no ring marks him then. A line that holds him stays.
var one_sign := false
# The cage while it is that first thing to strike. Null when the first step is a slam.
var out: CageOut
var arrivals := 0
var slams := 0
var _has_slammed := false
var _crewless := false
var last_punch := 0.0
var _awake := false
var _called := false
var _since_blow := INF
var _since_slam := INF
var _since_prop := INF
var _since_count := INF
var _waited := 0.0
var _counted := 0
var _dawdled := 0.0
var _prop_owed := -1.0
var _slam_spent := false
var _creaked := false
var _owed := {}
var _since_said := INF
var _said := {}
var _since_taken := INF
# A blow on the raised machine that has yet to show whether it took a piece, and what this lift has answered so far.
var _tried := {}
var _refused := {}
var _since_refused := INF
var _cage_chunks := -1
var _crews_held := false
var _awake_for := 0.0
var _unhelped := 0.0
var _rams := 0
var _was_inside := false
# The side of the held ramp the ball is being led round, 0.0 when its plate is in front of the ball.
var _round := 0.0
var _round_of := -1
# The same for the timbers, and for how long something has stood between them and the ball.
var _prop_round := 0.0
var _barred := 0.0
# The ramp the piece that stands now is to be won on, or -1 for whichever suits the ball.
var _ramp := -1
var _since_wrong := INF
var _clear_wait := 0.0
var _moving := 0
var _rode := 0.0
var _placed := 0
var _lands := Vector3.INF
var _lands_along := Vector3.FORWARD
var _lands_bend := Vector3.ZERO
var _lands_soon := 1.0
var _stood := Basis.IDENTITY


static func fits(warden) -> bool:
	return warden.spec.get("skips") is Array and not (warden.spec["skips"] as Array).is_empty()


# Asked while the Warden is set up, before flow reads the marks: the guide beacon would stand lit in the hoist's own
# ground, where it can be taken for the switch, and a shift that wakes Wardens early asks from how far this one calls.
# And he sleeps until the ball goes to him on purpose.
static func mark(warden) -> void:
	if fits(warden):
		warden.set_meta("hides_beacon", true)
		warden.set_meta("calls_from", CALL_REACH)
		warden.set_meta("sleeps", true)
		warden.set_meta("head", "hoist")


func open(warden: Object) -> void:
	var bearings: Array = warden.spec["skips"]
	hoist = Hoist.new(bearings.size())
	perches.resize(bearings.size())
	rig = Rig.new()
	_world(warden).add_child(rig)
	var deck: Vector3 = warden.home + Vector3.UP * (Hoist.LEVEL - warden.HALF_HEIGHT)
	rig.build(deck, bearings, warden.terrain, hoist, warden.fleet.ctx.terrain if warden.fleet != null else null)
	rig.follow(warden.target)
	rig.lay_roads(warden.target.ball_position())
	ore = OreFall.new(rig, warden)
	if warden.fleet != null and warden.fleet.ctx.flow != null:
		begin_with_cage(warden, cage_leads(warden.fleet.ctx.flow.stage_def()))
	warden.weight = BALL_WEIGHT_UNDER
	warden.goal = func(_ball: Vector3): return where_now(warden)
	warden.goal_sign = where_sign.bind(warden)
	warden.seen_by_camera = rig.tower_in_picture
	if warden.fleet != null:
		SignalLifetime.listen(rig, warden.fleet.events().slammed, _on_slammed.bind(warden))
		SignalLifetime.listen(rig, warden.fleet.events().enemy_struck, _on_struck.bind(warden))
		SignalLifetime.listen(rig, warden.fleet.events().warden_sighted, _on_named.bind(warden))
		rig.watch(warden.fleet.ctx.camera)
	SignalLifetime.listen(rig, warden.tree_exiting, _hold_crews.bind(warden, false))
	SignalLifetime.listen(rig, warden.tree_exiting, _on_warden_gone.bind(warden))


static func cage_leads(stage_row: Dictionary) -> bool:
	return stage_row.get("hoist_first_step", "") == RAM_CAGE


# Which step comes first. Sign, job, card and hint all follow.
func begin_with_cage(warden: Object, on: bool) -> void:
	cage_first = on
	if on and not warden.posture_model() is Posture:
		warden.replace_posture(Posture.new())
	out = rig.hang_out(on)
	_rode = hoist.ride()
	warden.set_meta("reveal", "hoist_ram_warden_reveal" if on else "swarm_warden_reveal")
	warden.set_meta("warden_hint", (Objectives.PIT_RAM if on else Objectives.PIT_SLAM) + ", then ram the Warden.")


# His name is on the screen: the tower answers to it, and from here on no other machine's bar stands there.
func _on_named(_stage: int, warden: Object) -> void:
	rig.stir_tower()
	warden.bar_claim = "warden"
	_quiet_lifts(warden, true)


# The rays round a lift beside him read as a place to slam. They are dull for as long as he is there. The lift works on.
func _quiet_lifts(warden: Object, on: bool) -> void:
	var flow: Object = warden.fleet.ctx.flow if warden.fleet != null else null
	var world: Object = warden.fleet.ctx.root.get("world") if flow != null and warden.fleet.ctx.root != null else null
	var machines: Object = world.contraptions.get(flow.stage()) if world != null else null
	if is_instance_valid(machines):
		machines.quiet_lifts(rig.global_position, rig.dish_radius, on)


func offset(warden: Object, delta: float) -> Vector3:
	_turn_solid(warden, delta)
	hoist.blocked = _ball_under(warden)
	hoist.step(delta)
	_read_touch(warden, delta)
	if out != null:
		out.step(delta)
	for event: Dictionary in hoist.drain():
		_on_event(warden, event)
	var flung := _throw(warden) if hoist.from_above and hoist.phase >= Hoist.Phase.FALLING else Vector3.ZERO
	rig.cast = flung
	rig.pose()
	_tell_moves(warden)
	warden.draw_beside(rig.rider_shift())
	return Vector3.UP * hoist.ride() + flung


func _turn_solid(warden: Object, delta: float) -> void:
	if _placed >= SOLID_FROM or delta <= 0.0:
		return
	_placed += 1
	warden.set_collision_layer_value(3, _placed >= SOLID_FROM)


# It is the machine that gives way, never the ball. One beside him is not under him: that is a ram.
func _ball_under(warden: Object) -> bool:
	var ball: Vector3 = warden.target.ball_position() - warden.global_position
	return Vector2(ball.x, ball.z).length() < warden.RADIUS + Tuning.RADIUS and ball.y < -warden.HALF_HEIGHT \
		and ball.y > -warden.HALF_HEIGHT - Tuning.RADIUS - OVER_BALL


# Where the last blow throws him, and on what way: out between the tower's legs and down in the line the ball rolls in.
# Nothing of the ball or the view is changed: it is he who comes to lie before them.
func _aim_throw(warden: Object, from: Vector3) -> void:
	var ball: Vector3 = warden.target.ball_position()
	var run: Vector3 = warden.target.planar_velocity()
	var lens: Camera3D = rig.get_viewport().get_camera_3d()
	var look := (-lens.global_basis.z).slide(Vector3.UP).normalized() if lens != null else run.normalized()
	_lands_along = run.normalized() if run.length() > 1.0 else look
	var free := _free_run(ball, run)
	# Over a ball that is slow or soon stopped the eye is close under his shaft: he leaves it all the sooner.
	_lands_soon = lerpf(LANDS_SOON.x, LANDS_SOON.y, clampf(run.length() / FAR_BALL, 0.0, 1.0) if free >= 1.0 else 0.0)
	# The faster it is the further off: a slow ball still gets to him in time, a fast one still sees him lie.
	var before := 4.0 + minf(run.length(), 55.0) * 0.15 if run.length() > 3.0 else 8.0
	var tries := []
	for seconds: float in LANDS_IN:
		for ahead: float in LANDS_AHEAD:
			for beside: float in LANDS_BESIDE:
				var at := ball + run * ROLLS_ON * minf(seconds, free) + _lands_along * ahead + _lands_along.cross(Vector3.UP) * beside
				at.y = rig.ground.height(at.x, at.z)
				tries.append([absf(ahead - before) * 0.5 + absf(beside) + 8.0 * (1.0 - seconds), at, seconds])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var least := INF
	for row: Array in tries:
		# Nothing further down the list can be better.
		if row[0] >= least:
			break
		var worth: float = row[0] + _landing_faults(row[1], ball + run * ROLLS_ON * minf(row[2], free), look)
		if worth >= least:
			continue
		for bend: Vector3 in _bends(row[1]):
			var way := worth + 400.0 * _stopped_on_the_way(from, bend, row[1])
			if way < least:
				least = way
				_lands = row[1]
				_lands_bend = bend
				hoist.throw_seconds = row[2]
			if way <= worth:
				break


# So many seconds the ball rolls on before a leg of the tower or a ramp stops it, one at the most: there he comes to it.
func _free_run(ball: Vector3, run: Vector3) -> float:
	for k in range(1, 25):
		var at := ball + run * k / 24.0
		at.y = maxf(rig.ground.height(at.x, at.z), rig.surface(at.x, at.z)) + Tuning.RADIUS + 0.5
		if (at - rig.global_position).slide(Vector3.UP).length() > rig.DECK_RADIUS and _stands_in(at, Tuning.RADIUS):
			return (k - 1) / 24.0
	return 1.0


# Straight there, or out through one of the tower's four open sides first.
func _bends(at: Vector3) -> Array[Vector3]:
	var ways: Array[Vector3] = [(rig.hole() + at) * 0.5]
	var to := (at - rig.hole()).slide(Vector3.UP).normalized()
	var sides := range(4).map(func(k: int) -> Vector3: return rig.bearings[0].rotated(Vector3.UP, TAU * k / 4.0))
	sides.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(to) > b.dot(to))
	for side: Vector3 in sides.slice(0, 2):
		for far: float in BENDS_AT:
			ways.append(rig.hole() + side * far)
	return ways


func _landing_faults(at: Vector3, ball: Vector3, look: Vector3) -> float:
	var faults := 0.0
	if (at - rig.global_position).slide(Vector3.UP).length() < rig.DECK_RADIUS + LANDS_CLEAR:
		faults += 500.0
	if rig.beside_ramps(at, LANDS_CLEAR) != at:
		faults += 200.0
	if _stands_in(at + Vector3.UP * (LANDS_ROOM + 1.0), LANDS_ROOM):
		faults += 400.0
	# In the picture, with nothing solid between him and the eye.
	var eye := ball + (Vector3.UP * EYE_UP - look * EYE_BACK)
	var there := at + Vector3.UP * LANDS_ROOM
	faults += HIDDEN * int(not rig.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, there, 1)).is_empty())
	if (there - eye).slide(Vector3.UP).angle_to(look) > EDGE:
		faults += HIDDEN
	return faults


# How many places of his way lie in the iron or a ramp.
func _stopped_on_the_way(from: Vector3, bend: Vector3, to: Vector3) -> int:
	var stopped := 0
	for k in range(2, 20):
		stopped += int(_stands_in(_on_the_way(from, bend, to, k / 20.0) + Vector3.UP * FLIES_ROOM, FLIES_ROOM))
	return stopped


# Whether something solid of the park or the hoist is within `room` of this place. The ground is not.
func _stands_in(at: Vector3, room: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = room
	query.collision_mask = 1
	at.y = maxf(at.y, rig.ground.height(at.x, at.z) + room + 0.5)
	query.transform.origin = at
	return not rig.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


# From his shaft over the bend to where he comes down: on the ground early, then sliding on.
func _on_the_way(from: Vector3, bend: Vector3, to: Vector3, share: float) -> Vector3:
	var u := pow(share, 0.85 * _lands_soon)
	var at := from.lerp(bend, u).lerp(bend.lerp(to, u), u)
	at.y = lerpf(from.y, rig.ground.height(at.x, at.z) + LIES_UP * share, minf(1.0, pow(share / (DOWN_AT * _lands_soon), 1.5)))
	return at


# He leaves his shaft and nothing can run into him any more. How far he is from it now.
func _throw(warden: Object) -> Vector3:
	var from: Vector3 = warden.home + Vector3.UP * (hoist.ride() - warden.HALF_HEIGHT)
	if not _lands.is_finite():
		_aim_throw(warden, from)
		_stood = warden.basis
		for body: CollisionObject3D in [warden] + warden.find_children("*", "CollisionObject3D", true, false):
			body.collision_layer = 0
			body.collision_mask = 0
	var share := hoist.thrown_share()
	if share >= STRUCK_FROM and hoist.phase == Hoist.Phase.FALLING and not warden.staggered():
		warden.open_guard(Hoist.OPEN_MAX)
	rig.lean = Basis(Vector3.UP.cross(_lands_along).normalized(), TOPPLES * smoothstep(0.1, 1.0, share))
	warden.basis = rig.lean * _stood
	return _on_the_way(from, _lands_bend, _lands, share) - from


# The ball's own touch breaks him where he was thrown. He is not solid: it rolls on as it came.
func _read_touch(warden: Object, delta: float) -> void:
	# No blow counts in the step that opens his guard.
	if not _lands.is_finite() or hoist.phase != Hoist.Phase.FALLING or not warden.staggered():
		return
	var ball: Vector3 = warden.target.ball_position()
	var next: Vector3 = ball + warden.target.body().linear_velocity * delta
	if minf(rig.fallen_gap(ball), rig.fallen_gap(next)) <= Tuning.RADIUS:
		hoist.touch()


# Says when the cage starts on its way up or down and when it is at rest again. Its swing after a ram is no such way.
func _tell_moves(warden: Object) -> void:
	var rose := hoist.ride() - _rode
	_rode = hoist.ride()
	var now := 0
	if out != null and hoist.phase <= Hoist.Phase.SWARM:
		if out.stage == CageOut.Stage.HAULED:
			now = 1
		elif out.stage == CageOut.Stage.HOME and absf(rose) > MOVES:
			now = 1 if rose > 0.0 else -1
	_set_moving(warden, now)


func _set_moving(warden: Object, now: int) -> void:
	if now == _moving:
		return
	if _moving != 0:
		_tell(warden, STOPPED_FACT, rig.cage.global_position)
	_moving = now
	if now != 0:
		_tell(warden, HAULED_FACT if now > 0 else DOWN_FACT, rig.cage.global_position)


func _tell(warden: Object, fact: String, at: Vector3) -> void:
	if warden.fleet != null:
		warden.fleet.events().world_fact.emit(fact, at)


func step(warden: Object, delta: float) -> void:
	_since_blow += delta
	_since_slam += delta
	_since_said += delta
	_since_prop += delta
	_since_taken += delta
	_ram_cage(warden)
	_read_ball(warden, delta)
	_read_pass(warden, delta)
	_judge_try(warden, delta)
	_read_count(delta)
	_hold_mark(warden, delta)
	_teach(warden, delta)
	_send_crew_home()
	_hold_window(warden, delta)
	_show_height(warden)
	if rig.in_last_seconds() and not _creaked:
		_tell(warden, OreFall.CREAK, warden.strike_point_at())
	_creaked = rig.in_last_seconds()
	var target: Object = warden.target
	var away := Vector2(target.ball_position().x - rig.global_position.x, target.ball_position().z - rig.global_position.z).length()
	if out != null and out.stage != CageOut.Stage.HOME:
		away = minf(away, rig.to_cage_out(target.ball_position()).slide(Vector3.UP).length())
	_called = away <= CALL_LEAVE if _called else away <= CALL_REACH and _arrived(warden)
	if not _awake:
		if _engaged(warden) or _woken_before(warden) or meant(warden):
			wake(warden)
		elif rig.in_cage(target.ball_position()):
			_sleep_on(warden)
	# The fight is on from the moment the job is first said, so no other job arrives in the middle of it.
	if _awake:
		_open_fight(warden)
		_hold_crews(warden, away <= (CREWS_BACK if _crews_held else CREWS_AWAY))
		_clear_crews(warden, delta)
		# A lift can be built after the fight has begun.
		if _crews_held:
			_still_lifts(warden, true)
		_awake_for += delta
	_read_wrong(warden, delta)
	_call(warden, delta)
	if out != null and _opens(warden):
		# A ball that stopped after its slam is shown the way out to him, and the small ones leave that way free.
		LandingBook.lead_out((warden.strike_point_at() - warden.target.ball_position()).slide(Vector3.UP))
	ore.spares_ramps = _wants_slam(warden) or _since_slam < PLATE_SAFE
	var ore_falls := not _wants_ram(warden) and not _hauling() and (_has_slammed or not hoist.learning() or _awake_for >= (NO_ORE if out == null else NO_ORE_CAGE))
	ore.step(delta, _awake and away <= (ORE_REACH if out != null and hoist.learning() else ENGAGE_REACH) and not lesson.busy() and ore_falls,
		Hoist.Phase.SKIP if hoist.learning() else hoist.phase, _goal(warden, delta))


# Whether a blow on a ramp is what the fight wants now.
func _wants_slam(warden: Object) -> bool:
	return hoist.phase <= Hoist.Phase.SWARM and not _opens(warden)


# Whether the first step is to ram the cage, and still to be done.
func _wants_ram(warden: Object) -> bool:
	return _cage_step() and not _opens(warden)


# The stage has him begin with the cage outside, and its piece still stands. No slam on a skip counts yet.
func _cage_step() -> bool:
	return out != null and hoist.phase == Hoist.Phase.SKIP


# The cage is on its way from where it was struck to its Warden. That is only to look at: the ramp can be slammed already.
func _hauling() -> bool:
	return out != null and out.on_its_way()


# The first step: a ram on the cage outside, with any key and from any side, or a slam on it from above. One ram or two
# soft ones spring its lid, and the first piece goes. The ball is never touched.
func _ram_cage(warden: Object) -> void:
	if out == null or out.stage == CageOut.Stage.HOME:
		return
	var kit: Object = warden.target.get("kit")
	_meet_cage(warden, warden.target.ball_position(), kit != null and kit.slamming)


# Once in a pass, whatever the ball does while it is there.
func _meet_cage(warden: Object, ball: Vector3, slam: bool) -> void:
	var velocity: Vector3 = warden.target.body().linear_velocity
	var ram := out.meet(rig.in_cage_out(ball), rig.clear_of_cage_out(ball), velocity, slam, rig.hand_of_cage_out(ball, velocity))
	if ram == CageOut.NONE:
		return
	wake(warden)
	_unhelped = 0.0
	_since_wrong = 0.0
	rig.ram_cage(velocity, ram == CageOut.RUNG)
	rig.stir_tower()
	_tell(warden, CAGE_FACTS[ram], rig.cage_top())
	if ram == CageOut.RUNG:
		_awake_for = 0.0
		ore.wait_at_most(FIRST_ORE)
		warden.lose_piece()
		# The ramp behind the cage is lit in this same step, so that a fast ball has all the way there to read it.
		mark_on.start_at(0)
		rig.light_ramp(0)


# The ramp to strike stands out, and his lamp follows the ball.
func _call(warden: Object, delta: float) -> void:
	rig.watch_ball((_called or _awake) and hoist.phase <= Hoist.Phase.PROP and not warden.staggered())
	var on: bool = _wants_slam(warden) and mark_on.held >= 0
	_unhelped = _unhelped + delta if on and (_called or _awake) else 0.0
	var ram := _wants_ram(warden)
	rig.call_ramp(mark_on.held if on and not ram else -1, _louder())
	rig.call_cage(ram, _louder())


func _louder() -> bool:
	return _unhelped >= HELP_AFTER


# While the lid is shut: a hard ram on the ramp to strike counts half. One on the tower, on another ramp or through the
# bars of the cage is answered where it was, and the eye goes from there to that ramp.
func _read_wrong(warden: Object, delta: float) -> void:
	_since_wrong += delta
	var ball: Vector3 = warden.target.ball_position()
	var velocity: Vector3 = warden.target.body().linear_velocity
	var knocked := rig.read_knock(ball, velocity)
	var inside := rig.in_cage(ball)
	# Through its bars, or stopped hard by what hangs in it: either is one ram on the cage.
	var rammed: bool = (inside and not _was_inside and velocity.length() >= RAM_SPEED) or (knocked == Rig.TOWER and rig.at_deck(ball))
	_was_inside = inside
	if not (_called or _awake) or not _wants_slam(warden) or _raised() or lesson.busy() or mark_on.held < 0:
		return
	if knocked == mark_on.held and not _wants_ram(warden):
		_half(warden, knocked, ball)
	elif (rammed or knocked != Rig.NOBODY) and _awake and _since_wrong >= WRONG_EVERY:
		_since_wrong = 0.0
		if rammed:
			rig.refuse(ball, false)
		_miss(ball, warden)


# The right thing done the wrong way.
func _half(warden: Object, i: int, ball: Vector3) -> void:
	_say(warden, {"skip": i, "answer": Hoist.WEAK, "reach": 0.25, "at": ball})
	_rams += 1
	if _rams >= RAMS_WAKE:
		wake(warden)


# Once in a fight, from the first call on, asleep or not, unless the player has slammed before.
func _teach(warden: Object, delta: float) -> void:
	if not _called or _wants_ram(warden) or _hauling():
		return
	if _has_slammed or not hoist.learning():
		lesson.end()
		return
	var run: Vector3 = warden.target.planar_velocity()
	if lesson.step(delta, rig, hoist, mark_on.held, warden.target.ball_position(), run.length()):
		rig.answer(lesson.skip, Hoist.COUNTED, 1.0)
		_dust(warden, rig.skip_mark(lesson.skip))
		if warden.fleet != null:
			for fact in [OreFall.FACT, ANSWERS[Hoist.COUNTED]]:
				warden.fleet.events().world_fact.emit(fact, rig.skip_mark(lesson.skip))


func on_chunk_lost(warden: Object, left: int) -> void:
	_since_taken = 0.0
	rig.stir_tower()
	rig.wince()
	hoist.lose_chunk(left)
	# The ramp that was not used yet is next, from this moment on.
	_ramp = (hoist.last_skip + 1) % perches.size() if out != null and left == 2 and slams > 0 else -1
	if left == 3 and not hoist.teaches:
		_seat(warden, hoist.last_skip)
	elif left == 2:
		for i in perches.size():
			_seat(warden, i)
	elif left == 1:
		for perch in perches:
			if perch != null:
				perch.leave()


func awake() -> bool:
	return _awake


# He stays awake from here on. While the park still holds him back nothing wakes him.
func wake(warden: Object) -> void:
	if _awake or _held(warden):
		return
	_awake = true
	rig.stir_tower()
	warden.set_meta("sleeps", false)
	if warden.fleet != null and warden.fleet.ctx.get("given") != null:
		warden.fleet.ctx.given.take(WOKEN)
	_open_fight(warden)


func _woken_before(warden: Object) -> bool:
	return warden.fleet != null and warden.fleet.ctx.get("given") != null and warden.fleet.ctx.given.taken(WOKEN)


# Whether the ball goes to him on purpose: up a ramp, onto a skip or with a will in between the bars of his cage. A ball
# that rolls by over the floor, past the tower or under it, wants nothing of him, however near it comes.
func meant(warden: Object) -> bool:
	var ball: Vector3 = warden.target.ball_position()
	var velocity: Vector3 = warden.target.body().linear_velocity
	if _wants_ram(warden) and CageOut.heads_for(rig.to_cage_out(ball), velocity):
		return true
	return rig.climbs(ball, velocity) or (rig.in_cage(ball) and velocity.length() >= RAM_SPEED) \
		or range(rig.skips.size()).any(func(i: int) -> bool: return rig.touches(i, ball))


# What a player should do next, as an objective id. Blank while he sleeps and the ball is far off.
func job(warden: Object) -> String:
	if not _awake and not _called:
		return ""
	if hoist.phase >= Hoist.Phase.PROP:
		return "knock_prop"
	if warden.staggered():
		return "ram_warden"
	if _wants_ram(warden):
		return "ram_cage"
	return "clear_skip" if _all_guarded() else "slam_skip"


# Where to go while the lid is shut: the ramp to slam. Null while the machine itself is the thing to strike.
func where_now(warden: Object) -> Variant:
	if hoist.phase >= Hoist.Phase.FALLING:
		return Vector3.INF
	return mark_on.at if (_awake or _called) and (_wants_slam(warden) or _shows_count() or hoist.hanging()) and mark_on.at.is_finite() else null


# What to do there, for the sign on it. It stands larger for a player who has not found it.
func where_sign(warden: Object) -> Dictionary:
	var place: Variant = where_now(warden)
	if place == null or not place.is_finite():
		return {}
	var head := "ram" if _wants_ram(warden) or hoist.hanging() else "slam"
	if _leads_round(warden):
		head = "round_right" if _round < 0.0 else "round_left"
	elif hoist.hanging() and _prop_round != 0.0:
		head = "round_right" if _prop_round < 0.0 else "round_left"
	var sign := {"head": head, "swell": (LOUDER if _louder() else SIGN_SIZE) * _count_jump()}
	if hoist.hanging():
		sign["marks"] = Vector2i(hoist.chips, Hoist.PROP_CHIPS)
	elif head == "slam":
		sign["marks"] = Vector2i(hoist.shares_done(), hoist.shares())
	return sign


# How many blows of this step are won: slams on the ramps, or timbers struck away.
func _read_count(delta: float) -> void:
	_since_count += delta
	var now := hoist.chips if hoist.phase == Hoist.Phase.PROP else hoist.shares_done()
	if now > _counted and not _cage_step():
		_since_count = 0.0
		if hoist.phase <= Hoist.Phase.SWARM:
			rig.count(hoist.last_skip)
	_counted = now


# The slam that brings him down is counted at its ramp until he is there to be struck.
func _shows_count() -> bool:
	return hoist.phase <= Hoist.Phase.SWARM and _since_count < COUNT_SHOWN and not hoist.is_open() and not _cage_step()


func _count_jump() -> float:
	if MotionPrefs.reduced_motion or _since_count > COUNT_JUMP_S:
		return 1.0
	return snappedf(1.0 + COUNT_JUMPS * sin(PI * _since_count / COUNT_JUMP_S), 0.02)


# Whether the sign stands beside a ramp now, to be followed, and not at a thing to strike.
func _leads_round(warden: Object) -> bool:
	return _round != 0.0 and _wants_slam(warden) and not _wants_ram(warden)


func targets(warden: Object) -> Array:
	if hoist.phase == Hoist.Phase.PROP:
		return [{"what": "prop", "at": rig.prop_mark()}] if hoist.hanging() and _prop_round == 0.0 else []
	if hoist.phase > Hoist.Phase.PROP:
		return []
	if not mark_on.at.is_finite() or _leads_round(warden):
		return []
	return [{"what": "ram" if (_opens(warden) and not _shows_count()) or _wants_ram(warden) else "skip", "at": mark_on.at}]


# Whether a slam landing at `at` is a blow on a free skip. `from_above`: at whatever height over it.
func takes_slam(at: Vector3, from_above := false) -> bool:
	if _cage_step():
		return false
	var i := rig.slammed_skip(at, INF if from_above else Rig.SLAM_HIGH)
	return i >= 0 and not guarded(i)


# From the blow that counts until the machine has sunk again, the thing to strike is the Warden itself.
func _opens(warden: Object) -> bool:
	return warden.staggered() or hoist.is_open() or hoist.coming()


# Where the ball should go now with nothing red on the way: to the open Warden, and to the place with the sign, be it a
# ramp, the way round one or the props, as long as the ball does go there. INF for nowhere.
func _goal(warden: Object, delta: float) -> Vector3:
	if not hoist.hanging() and (_opens(warden) or hoist.phase >= Hoist.Phase.PROP):
		_dawdled = 0.0
		return warden.strike_point_at() if hoist.phase < Hoist.Phase.PROP else rig.hole()
	var at := Vector3.INF
	if hoist.hanging():
		at = rig.hole() if _prop_round == 0.0 or not mark_on.at.is_finite() else mark_on.at
	elif out != null and _wants_slam(warden) and not _wants_ram(warden) and mark_on.at.is_finite():
		at = mark_on.at
	if not at.is_finite():
		_dawdled = 0.0
		return at
	var run: Vector3 = warden.target.planar_velocity()
	var way: Vector3 = (at - warden.target.ball_position()).slide(Vector3.UP)
	var goes := run.length() >= GO_SPEED and run.normalized().dot(way.normalized()) >= MAKES_FOR
	_dawdled = 0.0 if goes or minf(_since_prop, _since_slam) <= DAWDLES else _dawdled + delta
	return at if _dawdled < DAWDLES else Vector3.INF


func _worth(i: int) -> bool:
	if _ramp >= 0:
		return i == _ramp
	return out != null or not guarded(i) or _all_guarded()


# One mark at a time: on the ramp to strike, then, as the cage comes up, over to the Warden under it, and back.
func _hold_mark(warden: Object, delta: float) -> void:
	if hoist.phase > Hoist.Phase.SWARM:
		mark_on.drop()
		if hoist.hanging():
			_mark_props(warden, delta)
		else:
			mark_on.hide()
		return
	if _opens(warden):
		if _shows_count():
			return
		mark_on.drop()
		mark_on.point_at("ram", warden.strike_point_at(), delta)
		return
	var marks: Array[Vector3] = []
	var open: Array[bool] = []
	for i in rig.skips.size():
		marks.append(rig.crest_mark(i))
		open.append(_worth(i))
	if _ramp >= 0 and mark_on.held != _ramp:
		mark_on.start_at(_ramp)
	if not lesson.busy():
		mark_on.step(delta, warden.target.ball_position(), warden.target.body().linear_velocity, marks, rig.bearings, open,
			rig.round_mark(mark_on.held, _round) if out != null and _round != 0.0 and mark_on.held >= 0 else Vector3.INF)
	if _wants_ram(warden):
		mark_on.point_at("cage", rig.cage_mark(warden.target.ball_position()), delta)
	else:
		# Where no cage hangs outside, the ball comes from the front and is not led.
		_round = 0.0 if out == null else rig.way_round(mark_on.held, warden.target.ball_position(), warden.target.body().linear_velocity, _round if mark_on.held == _round_of else 0.0)
		_round_of = mark_on.held
		if _round != 0.0:
			mark_on.point_at("round%d" % mark_on.held, rig.round_mark(mark_on.held, _round), delta)
		else:
			mark_on.point_at("skip%d" % mark_on.held, rig.plate_mark(mark_on.held), delta)


# On the timbers that stand, or beside the foot of the tower that is in the way of them.
func _mark_props(warden: Object, delta: float) -> void:
	var ball: Vector3 = warden.target.ball_position()
	var way: Dictionary = rig.way_to_props(ball, _prop_round) if out != null and rig.look_for_ways() else {}
	_barred = 0.0 if way.is_empty() else _barred + delta
	if way.is_empty() or (_prop_round == 0.0 and _barred < BARRED):
		_prop_round = 0.0
		mark_on.point_at("prop%d" % hoist.chips, rig.prop_mark(), delta)
		return
	_prop_round = way["side"]
	mark_on.point_at("prop_round", way["at"], delta)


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


# What a job in the park that is done has taken from him, by the names in the park's row. Each counts once and shows at once.
func help(names: Array) -> void:
	if NO_CREW in names and not _crewless:
		_crewless = true
		rig.own_skips()
		for perch in perches:
			if perch != null:
				perch.leave()
	if HE_SLIPS in names and not hoist.slips:
		hoist.slips = true
		rig.own_cage()


func _seat(warden: Object, i: int) -> void:
	if _crewless or warden.fleet == null or (perches[i] != null and not perches[i].alive().is_empty()):
		return
	perches[i] = warden.fleet.spawn_formation(Perch.new(warden.fleet, rig.skip_mark(i), rig.bearings[i], rig.ground), rig.skip_mark(i))
	for drone in perches[i].alive():
		drone.terrain = rig.ground


func _read_ball(warden: Object, delta: float) -> void:
	var target: Object = warden.target
	var ball: Vector3 = target.ball_position()
	var velocity: Vector3 = target.body().linear_velocity
	var blow: Dictionary = rig.read_blow(ball, velocity, delta)
	if _wants_ram(warden):
		if not blow.is_empty() and _awake and _since_wrong >= WRONG_EVERY:
			_since_wrong = 0.0
			_miss(ball, warden)
		return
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
	if hoist.hanging():
		_touch_prop(ball, Vector2(velocity.x, velocity.z).length(), target.heft(), delta)


# A ball that runs into the prop. One still in the air owes its blow: the slam it may be on its way to is the same one.
# After a slam the ball's own bounces against the timbers are part of it, until it has been away from the hole.
func _touch_prop(ball: Vector3, speed: float, heft: float, delta: float) -> void:
	var low: bool = ball.y - rig.global_position.y < LOW
	var near: bool = rig.by_hole(ball)
	_slam_spent = _slam_spent and near
	if rig.meets_prop(ball, delta):
		if speed * Hoist.share_of(heft) >= Hoist.PROP_BREAK or (low and not _slam_spent):
			_hit_prop(speed, heft)
		elif not _slam_spent:
			_prop_owed = LANDED
	elif _prop_owed >= 0.0:
		_prop_owed -= delta if low else 0.0
		if _prop_owed < 0.0 or not near:
			_hit_prop(speed, heft)


func _hit_prop(speed: float, heft: float) -> void:
	_prop_owed = -1.0
	_since_prop = 0.0
	hoist.hit_prop(speed, heft)


# Every slam at the hole takes one timber, however often the ball has bounced there without leaving it.
func _slam_prop(at: Vector3, warden: Object) -> void:
	if not hoist.hanging() or not rig.slammed_prop(at):
		_miss(at, warden)
		return
	_slam_spent = true
	if _since_prop > ONE_BLOW:
		_hit_prop(0.0, warden.target.heft())


# A ball that went through the gantry, beside a post or over the bar and never met the skip.
func _read_pass(warden: Object, delta: float) -> void:
	if not _owed.is_empty():
		_owed["left"] -= delta
		if _owed["left"] <= 0.0:
			_say(warden, _owed)
	var ball: Vector3 = warden.target.ball_position()
	var i := rig.read_pass(ball, delta, mark_on.held)
	if i >= 0 and _awake and not _wants_ram(warden) and hoist.phase <= Hoist.Phase.SWARM and not hoist.is_open():
		if rig.beside_gantry(i, ball):
			rig.puff(ball)
		_say(warden, {"skip": i, "answer": Hoist.NOTHING, "reach": 0.0, "at": ball})


# One answer to a pass, seen at the skip and at the platform and heard at the skip.
func _say(warden: Object, event: Dictionary) -> void:
	_owed = {}
	var i: int = event["skip"]
	if _since_said <= ONE_PASS and _said["skip"] == i and (event["answer"] != Hoist.COUNTED or _said["answer"] == Hoist.COUNTED):
		return
	_said = event
	_since_said = 0.0
	rig.answer(i, event["answer"], event["reach"])
	if i == mark_on.held and event["answer"] != Hoist.NOTHING:
		_unhelped = 0.0
	if event["answer"] == Hoist.WEAK:
		rig.spill(i)
		rig.look_round()
	if event["answer"] != Hoist.NOTHING:
		mark_on.struck(i)
	elif guarded(i):
		perches[i].flare()
	if warden.fleet != null:
		warden.fleet.events().world_fact.emit(ANSWERS[event["answer"]], event.get("at", rig.skip_mark(i)))


func _raised() -> bool:
	return hoist.phase <= Hoist.Phase.SWARM and hoist.height >= RAISED_FROM and not hoist.showing()


# Told before the blow is judged, so what it took shows a moment later.
func _on_struck(enemy: Node3D, kind: String, _force: float, warden: Object) -> void:
	if enemy != warden or not is_instance_valid(warden):
		return
	if not _awake:
		# Of the blows on himself only the ball's own wake him, never a shot or the weather. A thrown disc also counts as
		# a ram, so the ball has to be at his deck for it.
		if kind in CONTACT and rig.at_deck(warden.target.ball_position()):
			wake(warden)
		else:
			_sleep_on(warden)
		return
	if not _raised() or warden.lined_hardpoint() >= 0:
		return
	var how := RAM if kind in CONTACT else SHOT
	if _tried.is_empty() or (how == RAM and _tried["how"] == SHOT):
		_tried = {"how": how, "chunks": warden.chunks_left(), "left": SLAM_MAY_COME}


# A ram or a shot at the raised machine that took nothing says so, also a ball that only went through its bars.
func _judge_try(warden: Object, delta: float) -> void:
	_since_refused += delta
	if not _raised():
		_tried = {}
		_refused = {}
		_cage_chunks = -1
		return
	var inside: bool = rig.in_cage(warden.target.ball_position())
	if inside and _cage_chunks < 0:
		_cage_chunks = warden.chunks_left()
	elif not inside and _cage_chunks >= 0:
		if _cage_chunks == warden.chunks_left():
			_refuse(warden, RAM)
		_cage_chunks = -1
	if _tried.is_empty():
		return
	_tried["left"] -= delta
	if _tried["left"] <= 0.0:
		if _tried["chunks"] == warden.chunks_left():
			_refuse(warden, _tried["how"])
		_tried = {}


# A shot or a push does nothing to him while he sleeps. His cage shakes it off, and the arrow over the nearer skip says where to go.
func _sleep_on(warden: Object) -> void:
	if _held(warden) or _since_refused < ASLEEP_EVERY:
		return
	_since_refused = 0.0
	if _wants_ram(warden):
		out.nudge(rig.to_cage_out(warden.target.ball_position()))
		return
	var ball: Vector3 = warden.target.ball_position()
	rig.refuse(ball, false)
	rig.answer(best_skip(ball), Hoist.WEAK, 0.0)
	if warden.fleet != null:
		warden.fleet.events().world_fact.emit(ANSWERS[Hoist.NOTHING], warden.global_position)


func _refuse(warden: Object, how: String) -> void:
	# The pass that brought the ball here has just been told off already.
	if _since_said <= ONE_PASS and _said["answer"] == Hoist.NOTHING:
		return
	if _since_taken < REFUSE_EVERY or _refused.has(how) and (how == SHOT or _since_refused < REFUSE_EVERY):
		return
	_refused[how] = true
	_since_refused = 0.0
	# Too early is not the wrong way: while the machine still rises nothing points at another one.
	rig.refuse(warden.target.ball_position(), warden.harpoon_anchor and hoist.speed <= 0.0)
	if warden.fleet != null:
		warden.fleet.events().world_fact.emit(ANSWERS[Hoist.NOTHING], warden.global_position)


# While the harpoon can take the machine, the small ones thrown off the skips keep out of its way.
func _send_crew_home() -> void:
	if hoist.phase == Hoist.Phase.SWARM and hoist.height >= GRAB_HEIGHT:
		for perch in perches:
			if perch != null:
				perch.go_home()


# With the last blow his small machines go dark and drop, so that none of them bursts in front of the eye at the end.
func _crews_drop(warden: Object) -> void:
	for crew in perches + [warden.guard]:
		if crew != null:
			for small in crew.alive():
				small.drop_out()


# A slam counts anywhere on a skip or the upper half of its ramp, at whatever speed it came in.
# One that does not count says so where it landed.
func _on_slammed(at: Vector3, _strength: float, _flatness: float, warden: Object) -> void:
	if not is_instance_valid(warden) or hoist.phase > Hoist.Phase.PROP or hoist.is_open():
		return
	if hoist.phase == Hoist.Phase.PROP:
		_slam_prop(at, warden)
		return
	if out != null and out.since_ram <= CAGE_BLOW and rig.to_cage_out(at).slide(Vector3.UP).length() <= CAGE_SAME:
		return
	if _wants_ram(warden):
		if rig.in_cage_out(at):
			_meet_cage(warden, at, true)
		else:
			_miss(at, warden)
		return
	var i := rig.slammed_skip(at)
	if i >= 0:
		wake(warden)
	if i >= 0 and out != null and guarded(i):
		# A slam is a slam: his small ones fly off that skip and it counts.
		perches[i].scatter(at)
	elif i < 0 or guarded(i):
		_miss(at, warden)
		if i < 0:
			rig.shed(at)
			_dust(warden, at)
		return
	_has_slammed = true
	_since_slam = 0.0
	if out != null:
		out.snap_home()
	var fresh := _since_blow > ONE_BLOW
	_since_blow = 0.0
	if not fresh:
		hoist.raise(hoist.slam_speed())
		return
	var punch: float = rig.slam_punch(i, at)
	if punch > 0.0:
		last_punch = punch
	hoist.strike(i, punch, warden.target.heft(), false, hoist.slam_speed())
	slams += 1
	# Who slams on the other one stays there for the next.
	_ramp = i if _ramp >= 0 else -1
	ore.shake()


func _miss(at: Vector3, warden: Object) -> void:
	if Vector2(at.x - rig.global_position.x, at.z - rig.global_position.z).length() <= MISS_REACH \
			or (_wants_ram(warden) and rig.to_cage_out(at).slide(Vector3.UP).length() <= CAGE_MISS):
		rig.puff(at)
		warden.fleet.events().world_fact.emit(MISS_FACT, at)
		_lead_to_mark(at, warden)


# A blow that went wide: the mark starts where it landed and goes to the ramp it belongs on, and that ramp's gantry
# shakes and clanks.
func _lead_to_mark(at: Vector3, warden: Object) -> void:
	if mark_on.held < 0 or _opens(warden):
		return
	mark_on.lead_from(at)
	rig.flare()
	if _wants_ram(warden):
		return
	# A miss elsewhere points to the active ramp without silencing a real pass there.
	rig.answer(mark_on.held, Hoist.NOTHING, 0.0)
	if warden.fleet != null and (_since_said > ONE_PASS or _said["skip"] != mark_on.held):
		warden.fleet.events().world_fact.emit(ANSWERS[Hoist.NOTHING], rig.skip_mark(mark_on.held))


func _arrived(warden: Object) -> bool:
	return warden.fleet == null or warden.fleet.ctx.flow == null or warden.fleet.ctx.flow.ball_is_low()


func _held(warden: Object) -> bool:
	return warden.fleet != null and warden.fleet.ctx.flow != null and warden.fleet.ctx.flow.warden_held()


func _engaged(warden: Object) -> bool:
	return warden.fleet != null and warden.fleet.ctx.flow != null and warden.fleet.ctx.flow.engaged()


# A crew that was waiting for the Warden to wake stands down.
func _open_fight(warden: Object) -> void:
	if warden.fleet != null and warden.fleet.ctx.flow != null:
		warden.fleet.ctx.flow.open_warden_fight()


# The fight's own drones on the skips are crowd enough: nobody else joins in.
func _hold_crews(warden: Object, held: bool) -> void:
	if held == _crews_held or warden.fleet == null or not is_instance_valid(warden.fleet.ctx.get("root")):
		return
	_crews_held = held
	_clear_wait = 0.0
	warden.fleet.ctx.root.world.director.hold_crews("fight", held)
	if not held:
		_still_lifts(warden, false)


func _still_lifts(warden: Object, still: bool) -> void:
	warden.fleet.ctx.root.world.still_lifts(rig.global_position, LIFTS_STILL, still)


# Machines that were here before, or were already on their way, go off in plain view.
func _clear_crews(warden: Object, delta: float) -> void:
	_clear_wait -= delta
	if not _crews_held or _clear_wait > 0.0 or warden.fleet.ctx.flow == null or warden.fleet.ctx.flow.gate == null:
		return
	_clear_wait = CLEAR_EVERY
	warden.fleet.ctx.flow.gate.send_off(rig.global_position, CREWS_CLEAR)
	if out != null and out.stage != CageOut.Stage.HOME:
		warden.fleet.ctx.flow.gate.send_off(rig.cage.global_position, CAGE_CLEAR)


# The Warden stays open while the ball climbs out of its own slam.
func _hold_window(warden: Object, delta: float) -> void:
	if not hoist.is_open():
		_waited = 0.0
		return
	if hoist.from_above and hoist.open_left <= WAITS_LAST and _waited < WAITS_FOR and _comes_at_him(warden):
		_waited += delta
		hoist.open_left = WAITS_LAST
		warden.open_guard(WAITS_LAST)
	if hoist.hold_left <= 0.0:
		return
	var velocity: Vector3 = warden.target.body().linear_velocity
	if Vector2(velocity.x, velocity.z).length() > GO_SPEED:
		hoist.release()
	else:
		warden.open_guard(hoist.open_left)


func _comes_at_him(warden: Object) -> bool:
	var run: Vector3 = warden.target.planar_velocity()
	var way: Vector3 = (warden.strike_point_at() - warden.target.ball_position()).slide(Vector3.UP)
	if run.length() < RAM_SPEED:
		return false
	var soon := way.dot(run) / run.length_squared()
	return soon > 0.0 and soon - WAITS_NEAR / run.length() <= WAITS_FOR and (way - run * soon).length() <= WAITS_NEAR


# The skip's drop is mostly under the ball. The dust is what a player sees of it.
func _raise_dust(warden: Object, thrown: float) -> void:
	if thrown >= DUST_THROW:
		var ball: Vector3 = warden.target.ball_position()
		_dust(warden, Vector3(ball.x, rig.ground.height(ball.x, ball.z), ball.z))


func _dust(warden: Object, at: Vector3) -> void:
	if warden.fleet != null and warden.fleet.combat.effects != null:
		warden.fleet.combat.effects.blast(at, DUST_REACH)


# The guard bar is the cage's height, so a player sees every blow count.
func _show_height(warden: Object) -> void:
	one_sign = (_wants_slam(warden) or _shows_count() or hoist.phase >= Hoist.Phase.PROP) and not _line_on(warden)
	if one_sign:
		warden.set_meta(ONE_SIGN, true)
	else:
		warden.remove_meta(ONE_SIGN)
	if _wants_slam(warden) or _shows_count():
		# Its ring would be a second mark beside the sign.
		warden.show_guard(0.0)
	elif hoist.phase < Hoist.Phase.PROP and not warden.staggered():
		warden.show_guard(hoist.height / Hoist.LEVEL)
	elif hoist.hanging():
		warden.show_guard(float(hoist.chips) / Hoist.PROP_CHIPS)
	var in_reach := hoist.phase < Hoist.Phase.PROP and not hoist.showing() and hoist.height >= GRAB_HEIGHT and not one_sign
	# An empty list of handles: no hook marks him or takes him while it could do nothing.
	if in_reach:
		warden.remove_meta(Augments.HANDLES)
	else:
		warden.set_meta(Augments.HANDLES, [])
	if warden.harpoon_anchor != in_reach:
		if not in_reach and warden.lined_hardpoint() >= 0:
			warden.target.cut_line("shrugged")
		warden.set_harpoon_anchor(in_reach)


func _line_on(warden: Object) -> bool:
	var kit: Object = warden.target.get("kit")
	return kit != null and kit.hooked and kit.on_body and kit.anchor_body == warden


func _on_event(warden: Object, event: Dictionary) -> void:
	match event["kind"]:
		Hoist.ARRIVED:
			arrivals += 1
			warden.open_guard(event["open"])
		Hoist.STRUCK:
			_raise_dust(warden, event["thrown"])
			if event["answer"] == Hoist.WEAK:
				_owed = event.merged({"left": SLAM_MAY_COME})
			else:
				_say(warden, event)
			if warden.fleet != null:
				warden.fleet.events().world_fact.emit(OreFall.CREAK, _event_at(warden, event))
		Hoist.RAISED:
			_say(warden, event)
		Hoist.CHIPPED, Hoist.PROP_OUT:
			_dust(warden, rig.hole())
			rig.stir_tower()
			if event["kind"] == Hoist.PROP_OUT and not hoist.from_above:
				warden.open_guard(Hoist.OPEN_MAX)
			if event["kind"] == Hoist.PROP_OUT:
				_crews_drop(warden)
		Hoist.NUDGED:
			if _wants_ram(warden):
				out.nudge(rig.to_cage_out(warden.target.ball_position()))
			elif mark_on.held >= 0:
				rig.answer(mark_on.held, Hoist.NOTHING, 0.0)
			for perch in perches:
				if perch != null:
					perch.scatter(perch.centre)
		Hoist.THROUGH:
			if hoist.from_above:
				_dust(warden, _lands)
			else:
				rig.break_deck()
				warden.open_guard(Hoist.OPEN_MAX)
		Hoist.BOTTOM:
			_break_cage(warden)
			_finish.call_deferred(warden)
	rig.show_event(event)
	var facts := THROWN_FACTS if hoist.from_above and THROWN_FACTS.has(event["kind"]) else FACTS
	if facts.has(event["kind"]) and warden.fleet != null:
		warden.fleet.events().world_fact.emit(facts[event["kind"]], _event_at(warden, event))


func _event_at(warden: Object, event: Dictionary) -> Vector3:
	if event["kind"] in [Hoist.CHIPPED, Hoist.PROP_OUT]:
		return rig.hole()
	if event["kind"] == Hoist.NUDGED:
		if _wants_ram(warden):
			return rig.cage_top()
		# It calls from the ramp to strike.
		return rig.crest_mark(mark_on.held) if mark_on.held >= 0 else rig.hole()
	return rig.skip_mark(event["skip"]) if event.has("skip") else warden.global_position


# With him goes his cage, whatever it was that beat him: its parts fly off to both sides of the ball's way.
func _break_cage(warden: Object) -> void:
	if hoist.from_above and _lands.is_finite():
		rig.break_cage(warden.target.body().linear_velocity if is_instance_valid(warden.target) else Vector3.ZERO)


func _finish(warden: Object) -> void:
	if is_instance_valid(warden) and not warden.is_dead() and warden.fleet != null:
		warden.fleet.combat.strike(warden, "ram", KILL_FORCE)


# The iron outlives the Warden when the fight was won, and goes with the stage.
func _on_warden_gone(warden: Object) -> void:
	ore.clear()
	_set_moving(warden, 0)
	_quiet_lifts(warden, false)
	if not warden.is_dead() or hoist.phase < Hoist.Phase.FALLING:
		rig.queue_free()
		return
	_break_cage(warden)
	rig.outlive(warden)


func _world(warden: Object) -> Node:
	return warden.world_root if warden.world_root is Node else warden.get_parent()
