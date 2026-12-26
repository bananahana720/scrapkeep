extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const Moorings := preload("res://src/combat/island_moorings.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# Each rope runs from a foot to the mountain, in the plane a ball flies in. So it meets every height of that flight.
# The first one comes up out of the cloud before the bowl, on the line off the last deck.
const FEET: Array[Vector3] = [Vector3(-16, 20, 228), Vector3(158, 46, 562), Vector3(-122, 46, 405)]
const TOPS: Array[Vector3] = [Vector3(-26, 140, 441), Vector3(79, 140, 541), Vector3(-70, 140, 496)]
# Where their eyes sit on the rock while the mountain hangs upright. The lines of the first two meet it there. The third
# passes beside it, so its end is drawn over to the nearest rock.
const HOLDS: Array[Vector3] = [Vector3(-28.94, 175.29, 503.65), Vector3(35.56, 191.68, 529.45), Vector3(-34.79, 190.32, 532.66)]
const BRAID := 11.15
const EYE := 13.0
const RAM := 8.0
# A rope is cut from a cable's flight, never by a hop. Three jumps off the lid of a winch end under this height above the
# ground, and the lowest flight that leads through a rope meets it 9 m higher.
const OFF_THE_DECK := 20.0
# Up to here there is only the drum. A ball that jumps into the rope above it is answered, at most so often.
const DRUM_M := 7.0
const ANSWER_EVERY_S := 1.0
# How far the mountain leans and drops with so many ropes gone, how soon it answers and how long it rocks.
# It must lean farthest about a second after the cut: a little later it stands too high for the ball's own camera.
const LEAN_DEG: Array[float] = [0.0, 12.0, 15.0, 20.0]
const SINK_M: Array[float] = [0.0, 10.0, 14.0, 17.0]
const ROCK_RATE := 2.7
const ROCK_DAMP := 0.2
# How hard the torn stone line pulls at the mountain. It must hang still again before the ball meets a rope.
const PULL_DEG_S := 18.0
const CENTRE := Vector3(0, 0, 520)
# After a cut the Warden hangs still for the lurch, then comes down on the line the ball rolls.
const LURCH_S := 0.7
const MEET_S := 3.6
const ARRIVE_S := 2.9
const ACROSS_MPS := 5.0
const MEET_WITHIN := 172.0
# Down there he holds his open hand out against the ball: the palm stands upright across its line, the eye looks at it,
# and the wide part of the palm begins at the ball's height.
const PALM_HEIGHT := 2.9
# The ring hangs higher than the hand, or it would stand in the ground.
const RING_RISE := 6.1
# The eye that is lit while he can be rammed, and how far its front is from its middle.
const EYE_BONE := "Lens"
const EYE_FRONT_M := 1.5
# He keeps before a ball that comes at him and would pass his middle by less than this, and lets every other one go.
const KEEPS_M := 5.0
const KEEPS_MPS := 8.0
# This near a ball touches him.
const SKIN := 0.05
const MISSED_S := 2.2
const FLUNG_S := 1.9
# The last blow: he flies off along the ball's own line, touches down three times, and lies after FALL. The mountain he held
# comes down on him then (isle_rig.gd), and with that the fight is over. He stays ahead of the ball all the way, so its
# pilot sees all of it.
const FALL := 3.1
const TOUCHES_S: Array[float] = [0.8, 1.6, 2.2]
const LEAPS_M: Array[float] = [10.0, 7.0, 3.0]
const EASES_S := 3.0
# So late he leaves the ball's line for the place beside it where he will lie.
const VEERS_S := 0.35
# He turns over once. From the last touch he has only so much left to fall, on his back, with the eye towards the ball.
const TURNS := TAU - PI * 0.5
const TOPPLES := deg_to_rad(68.0)
# His lamp flickers from the first touch and goes out when he lies.
const FLICKER_HZ := 11.0
# Without a mountain he comes to lie so far off.
const LIES_M := 110.0
const FELL_SHAKE := 0.4
const FELL_DB := 14.0
const LANDS_DB := 13.0
# All of it is heard from so near, on the side where it happens.
const FALL_HEARD_M := 7.0
# The band gives way to the fall for as long as it lasts.
const BAND_UNDER := 0.15
# What he dropped lies on the ball's way, so far in front of it, and not under the mountain with him.
const DROPS_AHEAD_M := 24.0
# Where his chain holds him.
const CHAIN_AT := Vector3(0.0, 3.0, 0.0)
# What the world is told when a rope is cut.
const ROPE_SNAPS := "warp_snapped"
const PLUCK_WARN := 0.9
const LANE_M := 365.0
const LANE_PAST_M := 15.0
# The floor stays quiet from a cut until the Warden was hit or missed, and so long after that.
const QUIET_S := 1.2
# A blow is only aimed at a ball that has been down so long. After a cut its pilot sees the mountain lean first, and
# nothing falls under a ball that rides a cable. A hop lower than this does not count as leaving the ground.
const DOWN_S := 1.5
const REACHES_S := 0.3
const DOWN_M := 8.0
# Rope and stone take turns. Between the end of one warning and the start of the next the floor is quiet: longer
# after the first cut than after the second.
const BETWEEN_S: Array[float] = [3.5, 2.5]
# Standing still is no shelter. A ball that creeps for so long gets one rope after another, and from the third on they
# come faster. It can jump a rope but hardly leave the stone's ring, so no stone falls on it. Rolling is the way out.
const CREEPS_MPS := 4.0
const STANDS_S := 2.0
const PRESS_S := 1.5
const ROLLS_MPS := 8.0
const ROLLS_S := 1.0
const BALLAST_WARN := 1.15
# What each blow is called when it was the last one (core/event_kinds.gd).
const ATTACK_IDS := {"pluck": "W08", "ballast": "W09"}
# The stone comes down so far ahead of the middle of its ring, where the ball sees it land.
const STONE_AHEAD := 5.0
# The string is heard three times: it runs out, pulls tight, a fifth higher, and snaps.
const TIGHTER := 1.5
# A sound farther off than this is brought so near, in its own direction.
const HEARD_M := 24.0

# The ways up out of the bowl: where the first cable takes the ball, and the ropes its last one can point at. Where the
# west wheel forks, one branch runs and the other stands still.
const WHEELS := [
	{"first": "bullwheel_east_1", "mouth": Vector3(80, 50, 650), "way": Vector3(85, 0, 18), "ropes": [1]},
	{"first": "bullwheel_west_1", "mouth": Vector3(-140, 50, 492), "way": Vector3(-85, 0, -17), "ropes": [2, 0]},
]
# A wheel's high sign is two posts on the ground, so far to each side of its ring. His hand breaks one that is this near it.
const POSTS_M := 25.0
const POST_REACH_M := 1.5
const FORK := {0: "bullwheel_west_3", 2: "bullwheel_west_5"}
# A rope is within reach of a ball so near, and so high above the bowl for every metre to it. Once it is, less will do.
const REACH_M := 235.0
const REACH_FROM_Y := 60.0
const REACH_RISE := 0.12
const REACH_KEEP := 0.05
# It must also head for the rope: so far beside it at most.
const PAST_M := 24.0
const PAST_KEEP_M := 34.0
# From farther than this it must also fly along the plane the rope stands in, where it meets the rope at any height. The
# kite's flight comes across it: a pilot who steers at the mark reaches the rope in 1 of 12, so it is shown a wheel.
const ACROSS_FROM_M := 45.0
const ACROSS_COS := 0.906
const ACROSS_KEEP_COS := 0.707
# This near its mouth a ride has just begun on a wheel. What it leads to is marked until the ball is down again.
const BOARDED_M := 14.0
const FIGHT_NEAR := 380.0
const FIGHT_FAR := 420.0
# A wheel must be so much nearer before the mark leaves the other one.
const NEARER_M := 40.0
const STUCK_S := 25.0

class Knots:
	extends "res://src/combat/boss_posture.gd"
	var mounted_warden: WeakRef

	func apply(result: Dictionary, frame: int) -> void:
		if result.get("knot", false) and chunks > 0:
			chunks -= 1
			shatter_frame = frame
			posture = 0.0

# What the mountain's rig reads.
var island_tilt_deg := 0.0
var island_sink := 0.0
var tilt_away := Vector3.FORWARD
var lean_deg := LEAN_DEG.duplicate()
var between_s := BETWEEN_S.duplicate()
var down_s := DOWN_S
var press_s := PRESS_S
var skin := SKIN
var keeps_m := KEEPS_M
var ram_mps := RAM
var palm_height := PALM_HEIGHT
# Ropes thrown since the last stone.
var ropes_running := 0
# Whether a line still brings him stones.
var _fed := true
# He does not know yet that he has none left: before his next blow he reaches for one.
var _reaches := false

# Which ropes are gone, how many blows the Warden took for them, and how often each attack came.
var gone: Array[bool] = [false, false, false]
var hits := 0
var plucks := 0
# How often he reached for a stone that was not there.
var reached := 0
var stones := 0
# How many blows of each kind met the ball.
var struck := {"pluck": 0, "ballast": 0}
# How often a rope was knocked and held, and how long ago each one was.
var knocks := 0
var answer_every_s := ANSWER_EVERY_S
var _knocked := PackedFloat32Array([INF, INF, INF])
# The same for the drums. They never give.
var thuds := 0
var _thudded := INF
var _speed_before := Vector3.ZERO
var _view: Moorings
var _rig
var _lean := Vector3.ZERO
var _lean_speed := Vector3.ZERO
var _lean_side := Vector3.RIGHT
var _sink_speed := 0.0
var _missed := false
var _since_cut := INF
var _hang := Vector3.ZERO
var _swing_from := Vector3.ZERO
var _meet := Vector3.INF
# Never without a direction: his stand is built from it, whoever cut the rope.
var _meet_way := Vector3.BACK
var _meet_side := 1.0
var _swing := -1.0
# How far to the side of the meeting place he stands, how far his hand is held out, and how he was turned before.
var _aside := 0.0
var _held := 0.0
var _held_from := 0.0
var _turned := Quaternion.IDENTITY
var _flung := -1.0
var _fling := Vector3.ZERO
var _fall := 0.0
# Where he comes to lie after the last blow.
var lies_at := Vector3.ZERO
# Is the mountain heard coming?
var _roars := false
var _hazards: Array[Dictionary] = []
var _reload := 2.0
var _still := 0.0
var _stands := false
var _rolls := 0.0
var _down := 0.0
var _next_string := 0
var _near := false
# Where the posts of the high signs stand that he has not broken.
var posts: Array[Dictionary] = []
var _aloft := false
var _wheel := -1
var _aboard := -1
var _rope := -1
var _idle := 0.0


func cuts() -> int:
	return gone.count(true)


# A rope has gone that the Warden has not paid for yet.
func open() -> bool:
	return cuts() > hits


# He is down, his hand is held out, and he waits where the ball is expected.
func stands_ready() -> bool:
	return open() and _flung < 0.0 and _swing >= MEET_S


# Where he waits, and the way a ball comes from which he waits for.
func meets() -> Dictionary:
	return {"at": _meet, "way": _meet_way}


# "Hit this now" is said as long as a ram counts: from the cut until the blow, also while he swings round for another try.
func shows_open() -> bool:
	return draws_hook()


# The front of the eye he holds out before his palm: that is what a ball meets first. INF while he cannot be rammed.
func open_point(w) -> Vector3:
	return _eye(w) * (Vector3.BACK * EYE_FRONT_M) if shows_open() else Vector3.INF


# His own lamps are dark while the one light says where to hit.
func lamps_out() -> bool:
	if _fall >= TOUCHES_S[0]:
		return _fall >= FALL or fmod(_fall * FLICKER_HZ, 1.0) < 0.55
	return shows_open()


# The middle of the eye, z out of it toward what it looks at. The bone's own y is the way it looks.
func _eye(w) -> Transform3D:
	var bone: Transform3D = w.bone_place(EYE_BONE)
	var on := bone.basis.orthonormalized()
	return Transform3D(Basis(on.x, -on.z, on.y), bone.origin)


# The hook's cross says GUARDED on a Warden nobody can hurt. Not while it hangs low, and not over the blow itself.
func laid_open() -> bool:
	return open() or _flung >= 0.0 or _fall > 0.0


# The hook means him while he can be hit, and never while he flies off.
func draws_hook() -> bool:
	return open() and _flung < 0.0 and _fall <= 0.0


func charge_allowed(_warden) -> bool:
	return false


func mount_offset(_warden, _clock: float) -> Vector3:
	return _hang


func install(w) -> void:
	var knots := Knots.new()
	w.replace_posture(knots)
	knots.chunks = FEET.size()
	w.set_meta("warden_hint", "")
	# A lit mast in the middle of the bowl looks like the switch. The mountain and its ropes are the sign.
	w.set_meta("hides_beacon", true)
	w.set_meta("hides_goal_mast", true)
	w.target.exceptions.hold(w)
	_view = Moorings.new()
	w.add_child(_view)
	_view.build(w.terrain, FEET, TOPS, HOLDS)
	_view.hang_hoops(WHEELS)
	for wheel: Dictionary in WHEELS:
		for side: float in [-1.0, 1.0]:
			posts.append({"first": wheel.first, "at": wheel.mouth + wheel.way.normalized().cross(Vector3.UP) * POSTS_M * side})


func step(w, delta: float) -> void:
	if not is_instance_valid(_rig):
		_rig = w.get_tree().get_first_node_in_group("island_rig")
		if is_instance_valid(_rig):
			# Continue keeps the park, and with it what a fight before this one did to the mountain.
			_rig.bring_to(_rig.HANGING, w.terrain, w.target)
			for wheel: Dictionary in WHEELS:
				_view.hang_sign(wheel.first, _rig.wheel_sign())
	var p = w.target
	var at: Vector3 = p.shown_position()
	var v: Vector3 = p.state.velocity
	var before := _speed_before
	_speed_before = v
	_rock(delta)
	if _fall > 0.0:
		if _fall < FALL or (is_instance_valid(_rig) and _rig.coming_down()):
			_fall_off(w, delta)
		else:
			var body := _leave_drop(w, at, v)
			if w.fleet != null and w.fleet.ctx != null and w.fleet.ctx.run != null:
				w.fleet.ctx.run.sails_out = true
			w.give_out()
			if is_instance_valid(_rig):
				_rig.bury(body)
		return
	_since_cut += delta
	_swing_core(w, at, v, delta)
	_break_posts(w)
	if at.distance_to(w.home) < 300.0 and (cuts() > 0 or open()):
		_attack(w, at, v, delta)
	if _fed and not _has_stones(w):
		_lose_stones(v)
	_step_reach(w, at, v, delta)
	_step_marks(w, at, v, delta)
	_find_way(w, at, v, delta)
	_view.call_rope(rope_to_cut())
	_view.advance(delta)
	_show_lights(w, at, delta)
	if open() and _flung < 0.0 and rams(w, at, v):
		_strike(w, v)
		return
	_thudded += delta
	if _thudded >= answer_every_s and _view.winch_hit(at, before, v) >= 0:
		_thud(w, at, before)
	for k in _knocked.size():
		_knocked[k] += delta
	var i := rope_round(at)
	if i < 0:
		return
	if rope_at(w.terrain, at) == i and v.length() >= RAM:
		_cut(w, i, at, v)
	elif not p.state.grounded and at.y > w.terrain.height(at.x, at.z) + DRUM_M and touches_rope(w.terrain, i, at - _view.sag_of(i, at.y)):
		_hold(w, i, at, v)


# His rings and the light in his eye. From the tick of the cut on only the eye is lit.
func _show_lights(w, at: Vector3, delta: float) -> void:
	_view.pose(w.global_position + Vector3.UP * RING_RISE * _held, at, gone, hits, open(), _rig)
	_view.light_eye(_eye(w), shows_open(), delta)


# Does this ball ram him? It must touch his picture, and drive at him: at the part it touches, or from before him against
# his palm.
func rams(w, at: Vector3, v: Vector3) -> bool:
	var to: Vector3 = w.nearest_point(at) - at
	if to.length() > Tuning.RADIUS + skin:
		return false
	var before: bool = _meet_way.dot(w.global_position - at) > 0.0
	return maxf(v.dot(to.normalized()), v.dot(_meet_way) * _held if before else 0.0) >= ram_mps


# The uncut rope a ball at this place can part, or -1.
func rope_at(terrain, at: Vector3) -> int:
	var i := rope_round(at)
	return i if i >= 0 and at.y > terrain.height(at.x, at.z) + OFF_THE_DECK else -1


# The middle of the rope a pilot sees, at this height. Whoever hits that rope cuts it.
func rope_middle(index: int, height: float) -> Vector3:
	return _view.middle_of(index, height) if is_instance_valid(_view) else slice_at(index, height)


# The lump on a rope is part of the rope a pilot sees, so it is hit as far out as it is drawn.
func _swell(index: int, height: float) -> float:
	return _view.swell_of(index, height) if is_instance_valid(_view) else 1.0


# The uncut rope round this place, or -1.
func rope_round(at: Vector3) -> int:
	for i in FEET.size():
		if gone[i]:
			continue
		var along := inverse_lerp(FEET[i].y, TOPS[i].y, at.y)
		if along < 0.0 or along > 1.0 or at.distance_to(rope_middle(i, at.y)) > BRAID * _swell(i, at.y) + Tuning.RADIUS:
			continue
		return i
	return -1


# Does a ball that is not high enough to part this rope touch it? Over a winch it is thin and bends to the lid's hole.
static func touches_rope(terrain, i: int, at: Vector3) -> bool:
	var high: float = at.y - terrain.height(FEET[i].x, FEET[i].z)
	var line := TOPS[i] - FEET[i]
	var steep := line.slide(Vector3.UP).length() / line.y
	var middle := slice_at(i, at.y) + line.slide(Vector3.UP).normalized() * (Rope.beside(high, steep) - steep * high)
	return at.distance_to(middle) <= BRAID * Rope.thickness(high) + Tuning.RADIUS


# The straight line from a rope's foot to its top, with the mountain upright.
static func slice_at(index: int, height: float) -> Vector3:
	var a: Vector3 = FEET[index]
	var b: Vector3 = TOPS[index]
	return a.lerp(b, clampf(inverse_lerp(a.y, b.y, height), 0.0, 1.0))


# Too low or too slow: the rope holds, and says so. The ball goes on as if nothing were there.
func _hold(w, i: int, at: Vector3, v: Vector3) -> void:
	if _knocked[i] < answer_every_s:
		return
	_knocked[i] = 0.0
	knocks += 1
	var way := v.slide(Vector3.UP)
	if way.length() < 1.0:
		way = (TOPS[i] - FEET[i]).slide(Vector3.UP).cross(Vector3.UP)
	_view.knock(i, at, way.normalized(), w.terrain)
	_sound(w, "guard_creak", at, 0.55)


# The drum is not what has to be hit: a short dead thud and a little dust, and nothing of it moves.
func _thud(w, at: Vector3, v: Vector3) -> void:
	_thudded = 0.0
	thuds += 1
	var way := v.slide(Vector3.UP)
	_view.knock_drum(at, way.normalized() if way.length() > 1.0 else Vector3.FORWARD)
	_sound(w, "land_thud", at, 0.6)


# The mountain falls over sideways in the picture of whoever cut the rope: away from the side the rope stood on.
func _cut(w, i: int, at: Vector3, v: Vector3) -> void:
	gone[i] = true
	_since_cut = 0.0
	_down = 0.0
	_swing = -1.0
	_meet = Vector3.INF
	var way := v.slide(Vector3.UP).normalized()
	if way == Vector3.ZERO:
		# A ball that falls upright through the rope has no way: he comes from where he hangs.
		var to_him: Vector3 = (w.global_position - at).slide(Vector3.UP)
		way = to_him.normalized() if to_him.length() > 1.0 else Vector3.BACK
	# He comes down this way when the ball has hardly any speed left to say it.
	_meet_way = way
	var across := way.cross(Vector3.UP)
	var middle := rope_middle(i, at.y)
	var rope := middle.slide(Vector3.UP) - CENTRE
	_lean_side = across * (-1.0 if rope.dot(across) > 0.0 else 1.0)
	_clear_marks()
	if cuts() == 1:
		_clear_the_floor(w)
	_missed = false
	_next_string = _next_rope(i)
	_idle = 0.0
	_aboard = -1
	_run_cables(w)
	_view.part_braid(i, at, across)
	_show_lights(w, at, 0.0)
	if is_instance_valid(_rig):
		_rig.shed_dust()
	_tell_cut(w, middle, way)
	_sound(w, "warn_tether", at, 0.85)


# The rope is struck and not the Warden: what is seen and told of it stands at the rope, and nothing at him.
func _tell_cut(w, at: Vector3, way: Vector3) -> void:
	_view.burst("cut", at, way, way, w.terrain)
	if w.fleet == null:
		return
	w.fleet.events().world_fact.emit(ROPE_SNAPS, at)
	var ctx = w.fleet.ctx
	if ctx != null and ctx.flow != null and ctx.flow.has_method("begin_fight"):
		ctx.flow.begin_fight()


# The circle that shows where a fight begins lies in the bowl. From the first cut on only blows are marked there.
func _clear_the_floor(w) -> void:
	var ctx = w.fleet.ctx if w.fleet != null else null
	if ctx != null and ctx.flow != null and ctx.flow.beacon != null:
		ctx.flow.beacon.retire_ring()


func _next_rope(after: int) -> int:
	for k in FEET.size():
		var i := (after + 1 + k) % FEET.size()
		if not gone[i]:
			return i
	return -1


# A weight on a spring. It goes past where it will hang and rocks back.
func _rock(delta: float) -> void:
	var goal: Vector3 = _lean_side * lean_deg[cuts()]
	var steps := maxi(1, ceili(delta * 120.0))
	var h := delta / steps
	for k in steps:
		_lean_speed += ((goal - _lean) * ROCK_RATE * ROCK_RATE - _lean_speed * 2.0 * ROCK_DAMP * ROCK_RATE) * h
		_lean += _lean_speed * h
		_sink_speed += ((SINK_M[cuts()] - island_sink) * ROCK_RATE * ROCK_RATE - _sink_speed * 2.0 * ROCK_DAMP * ROCK_RATE) * h
		island_sink += _sink_speed * h
	island_tilt_deg = _lean.length()
	if island_tilt_deg > 0.001:
		tilt_away = _lean / island_tilt_deg


# Where the mountain's tip has carried the hand that holds on to it.
func _under_the_tip(w) -> Vector3:
	if is_instance_valid(_rig):
		return _rig.tip_point() + Vector3.DOWN * (_rig.TETHER_LENGTH + _rig.GRIP.y) - w.home
	return Vector3.ZERO


func _swing_core(w, at: Vector3, v: Vector3, delta: float) -> void:
	var rest := _under_the_tip(w)
	if _flung >= 0.0:
		_flung += delta
		var t := minf(1.0, _flung / FLUNG_S)
		_hang = _swing_from + _fling * sin(PI * 0.5 * minf(1.0, t * 1.6))
		_hang = _hang.lerp(rest, smoothstep(0.35, 1.0, t))
		var over := smoothstep(0.0, 1.0, t)
		_held = minf(_held, 1.0 - over)
		w.basis = Basis(_fling.cross(Vector3.DOWN).normalized(), -TAU * over) * Basis(_turned.slerp(Quaternion.IDENTITY, over))
		if t >= 1.0:
			_flung = -1.0
			w.basis = Basis.IDENTITY
			_swing = -1.0
		return
	if not open() or _since_cut < LURCH_S:
		var back := 1.0 - exp(-5.0 * delta)
		_hang = _hang.lerp(rest, back)
		_held = lerpf(_held, 0.0, back)
		w.basis = Basis(w.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, back))
		_swing = -1.0
		return
	if _swing < 0.0:
		_swing = LURCH_S if _since_cut < MEET_S else 0.0
		_begin_swing(w)
		_meet_side = -signf(_lean_side.dot(v.cross(Vector3.UP))) if _lean_side.dot(v.cross(Vector3.UP)) != 0.0 else 1.0
	_swing += delta
	if _swing < ARRIVE_S:
		# It keeps to the line the ball rolls until it is down, then the line may change.
		_meet_way = v.slide(Vector3.UP).normalized() if v.slide(Vector3.UP).length() > 4.0 else _meet_way
		var ahead := at + v.slide(Vector3.UP) * (MEET_S - _swing)
		var from_middle := (ahead - CENTRE).slide(Vector3.UP).limit_length(MEET_WITHIN)
		_meet = CENTRE + from_middle
		_meet.y = w.terrain.height(_meet.x, _meet.z) + palm_height
	var across := _meet_way.cross(Vector3.UP) * _meet_side
	var down := smoothstep(LURCH_S, ARRIVE_S, _swing)
	if _swing < ARRIVE_S or not _keeps_before(at, v, across, delta):
		_aside = move_toward(_aside, minf(0.0, ACROSS_MPS * (_swing - MEET_S)), INF if _swing < ARRIVE_S else ACROSS_MPS * delta)
	_hang = _swing_from.lerp(_meet + across * _aside - w.home, down)
	_held = lerpf(_held_from, 1.0, down)
	w.basis = Basis(_turned.slerp(Quaternion(held_out(_meet_way)), down))
	var passed := _meet_way.dot(at - w.global_position) > EYE * 2.0 and _swing > ARRIVE_S
	if passed or _swing > MEET_S + MISSED_S:
		# Missed. It swings up and through and comes down again on whatever line the ball has by then.
		_missed = true
		_swing = 0.0
		_begin_swing(w)


# No post stands between a ball and the hand it is to hit: where he holds it down, it breaks what it touches.
func _break_posts(w) -> void:
	if _held < 0.5:
		return
	for i in range(posts.size() - 1, -1, -1):
		var at: Vector3 = posts[i].at
		at.y = w.global_position.y
		if at.distance_to(w.global_position) < 3.0 * EYE and w.nearest_point(at).distance_to(at) < POST_REACH_M:
			_view.break_sign(posts[i].first, at)
			posts.remove_at(i)


func _begin_swing(w) -> void:
	_swing_from = _hang
	_turned = w.basis.get_rotation_quaternion()
	_held_from = _held


# How he stands before a ball that rolls this way: the eye and the open palm face it, the fingers point up.
static func held_out(way: Vector3) -> Basis:
	return Basis(way.cross(Vector3.DOWN), way, Vector3.DOWN)


# A ball that comes at him meets the middle of his palm. One that turns away or drives past him he lets go.
func _keeps_before(at: Vector3, v: Vector3, across: Vector3, delta: float) -> bool:
	var closing := v.dot(_meet_way)
	var ahead := (_meet - at).dot(_meet_way)
	if closing < RAM or ahead < 0.0:
		return false
	var crosses := (at + v * (ahead / closing) - _meet).dot(across)
	if absf(crosses - _aside) > keeps_m:
		return false
	_aside = move_toward(_aside, crosses, KEEPS_MPS * delta)
	return true


func _signal_hit(w, speed: float) -> void:
	if w.fleet != null:
		w.fleet.events().enemy_struck.emit(w, "ram", speed)


func _strike(w, v: Vector3) -> void:
	_signal_hit(w, v.length())
	_sound(w, "smash_crack", w.global_position, 0.85)
	_view.light_eye(_eye(w), false, 0.0)
	hits += 1
	_idle = 0.0
	var heading := v.slide(Vector3.UP).normalized()
	_turned = w.basis.get_rotation_quaternion()
	if hits == FEET.size():
		_fall = 0.001
		_swing_from = w.global_position
		_fling = heading
		# The bar is empty with the blow. The fight ends when he has fallen.
		w.apply_posture_hit({"knot": true, "dealt": 0.0})
		# Nothing aims at him any more, and the hook has nothing to take of him.
		w.remove_from_group("enemy")
		w.set_meta(Augments.HANDLES, [])
		var park = _machines(w)
		if park != null:
			_view.leave_signs(park, w.fleet.ctx.events.stage_entered)
		_view.break_chain(w.global_transform * CHAIN_AT, _rig.tip_point() if is_instance_valid(_rig) else w.home)
		_clear_marks()
		lies_at = _swing_from + heading * LIES_M
		if is_instance_valid(_rig):
			_rig.bring_to(_rig.FALLING, w.terrain, w.target)
			lies_at = _rig.grave()
			var body := w.get_node_or_null("HeroWarden") as Node3D
			_rig.bury(_view.leave_remains(_rig.landmark.get_parent()))
			_cast_shade(body)
			_give_peace(w)
			_quiet_band(w, _rig.LANDS_S)
		return
	# The whole body goes the way the ball went, well ahead of it, and turns over once.
	_flung = 0.0
	_swing_from = _hang
	_fling = heading * 62.0 + Vector3.UP * 34.0
	_reload = QUIET_S
	_pay(w)


# He is thrown, and never stops before he lies: over the ground in one long slowing run, in two leaps, turning over.
func _fall_off(w, delta: float) -> void:
	var before := _fall
	_fall = minf(_fall + delta, FALL)
	if is_instance_valid(_rig):
		# The ball may still turn, and he and the mountain with it.
		lies_at = _rig.grave()
	var run := (1.0 - exp(-_fall / EASES_S)) / (1.0 - exp(-FALL / EASES_S))
	var to := (lies_at - _swing_from).slide(Vector3.UP)
	var along := _fling * to.dot(_fling)
	var at := _swing_from + along * run + (to - along) * smoothstep(VEERS_S, FALL, _fall)
	var leap := 0.0
	var from := 0.0
	for k in TOUCHES_S.size():
		if _fall < TOUCHES_S[k]:
			var t := (_fall - from) / (TOUCHES_S[k] - from)
			leap = LEAPS_M[k] * 4.0 * t * (1.0 - t)
			break
		from = TOUCHES_S[k]
	var over := (TURNS - TOPPLES) * minf(1.0, _fall / TOUCHES_S[2]) + TOPPLES * pow(clampf((_fall - TOUCHES_S[2]) / (FALL - TOUCHES_S[2]), 0.0, 1.0), 2.2)
	var straight := _turned.slerp(Quaternion(Basis.looking_at(-_fling)), smoothstep(0.0, TOUCHES_S[2], _fall))
	w.basis = Basis(_fling.cross(Vector3.DOWN).normalized(), -over) * Basis(straight)
	# He lies on what of him is lowest, however he is turned.
	var floor_y: float = w.terrain.height(at.x, at.z)
	var low: float = w.global_position.y - w.nearest_point(w.global_position + Vector3.DOWN * 500.0).y
	at.y = floor_y + maxf(low, 0.0) + leap
	_hang = at - w.home
	for touch: float in TOUCHES_S + [FALL]:
		if before < touch and _fall >= touch:
			_touch_down(w, Vector3(at.x, floor_y, at.z), touch)
	if is_instance_valid(_rig) and _rig.drops() and not _roars:
		_roars = true
		# The mountain comes, and it is heard before it is seen.
		_sound(w, "ring_out_fall", w.target.shown_position().move_toward(_rig.tip_point(), FALL_HEARD_M), 0.55, "slammed", LANDS_DB)
	_view.tumble(w.global_transform * CHAIN_AT, Vector3(lies_at.x, w.terrain.height(lies_at.x, lies_at.z), lies_at.z), _fling, _fall / FALL, TOUCHES_S[0] / FALL, w.target.shown_position(), delta)


func _touch_down(w, at: Vector3, when: float) -> void:
	_view.dust_up(TOUCHES_S.find(when), at)
	var near: Vector3 = w.target.shown_position().move_toward(at, FALL_HEARD_M)
	_sound(w, "slam_boom", near, 0.8 if when < FALL else 0.6, "slammed", FELL_DB)
	_sound(w, "chain_crash" if when < FALL else "drop_thud", near, 0.7, "slammed", FELL_DB)
	if when in [TOUCHES_S[0], FALL] and w.target.has_signal("shockwave"):
		w.target.shockwave.emit(at, FELL_SHAKE)


# While he hung in the sky he had no shadow. On the ground he has one.
func _cast_shade(body: Node3D) -> void:
	if body == null:
		return
	for part: MeshInstance3D in body.find_children("Body", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# What he drops falls where he is, so he is put there while his picture stays.
func _leave_drop(w, at: Vector3, v: Vector3) -> Node3D:
	var body := w.get_node_or_null("HeroWarden") as Node3D
	var lies := body.global_transform if body != null else Transform3D.IDENTITY
	var ahead := v.slide(Vector3.UP)
	var on := at + (ahead.normalized() if ahead.length() > KEEPS_MPS else _fling) * DROPS_AHEAD_M
	w.global_position = Vector3(on.x, w.terrain.height(on.x, on.z), on.z)
	if body != null:
		body.global_transform = lies
	var audio = _audio(w)
	if audio != null and is_instance_valid(_rig):
		# So large that it comes from everywhere.
		for boom: String in ["rockfall_boom", "crater_crump_sub_boom"]:
			audio.play("slammed", LANDS_DB, 0.65, "SFX", boom)
	return body


func _quiet_band(w, seconds: float) -> void:
	var audio = _audio(w)
	if audio != null:
		audio.dip(BAND_UNDER, seconds)


# Until the mountain stands nobody strikes at the pilot.
func _give_peace(w) -> void:
	var spawner = w.fleet.ctx.spawner if w.fleet != null and w.fleet.ctx != null else null
	if spawner != null and spawner.has_method("hold_blows_while"):
		spawner.hold_blows_while(_rig.coming_down)


# What the pilot needs now: a rope while in the air, a wheel that leads to one while down in the bowl.
func _find_way(w, at: Vector3, v: Vector3, delta: float) -> void:
	var out := at.distance_to(CENTRE + Vector3.UP * at.y)
	if out < FIGHT_NEAR and not _near:
		_near = true
		_run_cables(w)
	elif out > FIGHT_FAR:
		_near = false
	_idle += delta
	var world = _world_of(w)
	var riding: bool = world != null and world.ride != null
	if riding:
		for i in WHEELS.size():
			if at.distance_to(WHEELS[i].mouth) < BOARDED_M:
				_aboard = i
	elif at.y < REACH_FROM_Y:
		_aboard = -1
	if _aboard >= 0 and _leads(WHEELS[_aboard]):
		_rope = WHEELS[_aboard].ropes.filter(func(i: int) -> bool: return not gone[i])[0]
		_aloft = true
	else:
		rope_called(at, v)
	var nearest := INF
	for i in WHEELS.size():
		var away := at.distance_to(WHEELS[i].mouth) - (NEARER_M if i == _wheel else 0.0)
		if _leads(WHEELS[i]) and away < nearest:
			nearest = away
			_wheel = i


# The rope that is to be cut next, from wherever the ball is: the one it flies or rides to, else the one the marked wheel
# leads to. None while he is down to be hit.
func rope_to_cut() -> int:
	if not _near or _fall > 0.0 or open():
		return -1
	if _aloft:
		return _rope
	return WHEELS[_wheel].ropes.filter(func(i: int) -> bool: return not gone[i])[0] if _wheel >= 0 and _leads(WHEELS[_wheel]) else -1


# The uncut rope this flight can meet if nobody steers, or -1. Honest or not at all: a rope is never shown to a ball
# that is too low for it, too far from it or on its way past it.
func rope_called(at: Vector3, v: Vector3) -> int:
	var way := v.slide(Vector3.UP).normalized()
	var best := INF
	var found := -1
	for i in FEET.size():
		if gone[i]:
			continue
		var to := (rope_middle(i, at.y) - at).slide(Vector3.UP)
		var gap := to.length()
		var held := _aloft and i == _rope
		if gap > REACH_M or to.dot(way) <= 0.0 or absf(to.dot(way.cross(Vector3.UP))) > (PAST_KEEP_M if held else PAST_M) \
				or at.y - REACH_FROM_Y <= gap * (REACH_KEEP if held else REACH_RISE):
			continue
		var plane := (TOPS[i] - FEET[i]).slide(Vector3.UP).normalized()
		if gap > ACROSS_FROM_M and way.dot(plane) < (ACROSS_KEEP_COS if held else ACROSS_COS):
			continue
		if gap - (NEARER_M if held else 0.0) < best:
			best = gap - (NEARER_M if held else 0.0)
			found = i
	_aloft = found >= 0
	if found >= 0:
		_rope = found
	return found


func _leads(wheel: Dictionary) -> bool:
	return wheel.ropes.any(func(i: int) -> bool: return not gone[i])


# The machines and the ride belong to the game's world. The context itself has none.
static func _world_of(w):
	var ctx = w.fleet.ctx if w.fleet != null else null
	return ctx.root.get("world") if ctx != null and ctx.root != null else null


# The line that brought his stones tears out of the mountain: it is pulled over the way the ball went, and rocks back.
func _lose_stones(v: Vector3) -> void:
	_fed = false
	_reaches = true
	var way := _way_of(v)
	_lean_speed += way * PULL_DEG_S
	for i in FEET.size():
		if not gone[i]:
			_view.jolt(i, way)
	if is_instance_valid(_rig):
		_rig.shed_dust()


# They climb to him on a line, until a ball on the west wheel cuts it.
func _has_stones(w) -> bool:
	var world = _world_of(w)
	var line = world.get("stone_line") if world != null else null
	return line == null or line.feeds()


func _machines(w):
	var world = _world_of(w)
	return world.contraptions.get(w.fleet.ctx.flow.stage()) if world != null else null


func _run_cables(w) -> void:
	_view.start_signs()
	var machines = _machines(w)
	if machines != null:
		run_cables(machines)


# The wheels that lead to a rope run. The others stand still until the last rope is cut.
func run_cables(machines) -> void:
	var over := cuts() == FEET.size()
	for wheel: Dictionary in WHEELS:
		machines.stand_still(wheel.first, not over and not _leads(wheel))
	var forked: bool = machines.has_cable(FORK[2])
	machines.stand_still(FORK[2], gone[2] and not over)
	machines.stand_still(FORK[0], forked and not gone[2] and not over)


func plate_reading(_w) -> Dictionary:
	var job := ""
	if _near and _fall <= 0.0:
		job = "ram_warden" if open() and _flung < 0.0 else "cut_rope"
	return {"mount": "under_island", "job": job, "stuck": _idle > STUCK_S}


# One mark at a time.
func plate_targets(w) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _near or _fall > 0.0:
		return out
	if open() and _flung < 0.0:
		out.append({"at": open_point(w), "what": "ram"})
	elif _aloft or _wheel < 0:
		var at: Vector3 = w.target.shown_position()
		out.append({"at": rope_middle(_rope, at.y), "what": "rope"})
	else:
		out.append({"at": WHEELS[_wheel].mouth, "what": "wheel", "go": true})
	return out


func _pay(w) -> void:
	var paid: float = w.hp - w.max_hp * (FEET.size() - hits) / FEET.size()
	w.apply_posture_hit({"knot": true, "dealt": paid})
	w.take_damage(paid)


# Both blows are aimed at where a ball that does nothing will be when they fall.
static func whip_mark(parent: Node, terrain, string: int, at: Vector3, v: Vector3) -> Node3D:
	var aim := (at - FEET[string] + v * PLUCK_WARN).slide(Vector3.UP)
	# Past the ball wherever it is: from the first rope the far side of the bowl is 464 m away. The rope comes down on the
	# ground from above, so the cliff between the first foot and the bowl does not hold it off.
	return Telegraph.lane(parent, terrain, Threat.Type.LANE, FEET[string], aim, maxf(LANE_M, aim.length() + LANE_PAST_M), 13.0, 3.5, PLUCK_WARN, true)


static func ballast_mark(parent: Node, terrain, at: Vector3, v: Vector3) -> Node3D:
	return Telegraph.ring(parent, terrain, Threat.Type.INSTANT, at + v.slide(Vector3.UP) * BALLAST_WARN, 7.5, 4.0)


func _attack(w, at: Vector3, v: Vector3, delta: float) -> void:
	if w.target.state.grounded:
		_down += delta
	elif at.y > w.terrain.height(at.x, at.z) + DOWN_M:
		_down = 0.0
	_watch_pace(v.slide(Vector3.UP).length(), delta)
	if open() and not _missed:
		_reload = maxf(_reload, QUIET_S)
		return
	_reload = maxf(0.0, _reload - delta)
	var string := _next_string if _next_string >= 0 and not gone[_next_string] else _next_rope(0)
	# He does it as soon as the ball is down and no ram is due, and strikes only after it, with his whole warning.
	if _reaches and _down > REACHES_S and string >= 0 and (_flung < 0.0 or _flung > REACHES_S) and _hazards.is_empty():
		_reaches = false
		reached += 1
		_view.empty_hook().show_to(at, v, _way_of(v), w.terrain)
		_sound(w, "zipline_snap", at.move_toward(_view.empty_hook().place(), HEARD_M), 0.8)
		_quiet_band(w, Moorings.EmptyHook.HAULED_S)
		_reload = maxf(_reload, Moorings.EmptyHook.WHOLE_S)
	if _reload > 0.00001 or _down < down_s:
		return
	var warn := PLUCK_WARN
	var pause: float = between_s[clampi(cuts() - 1, 0, 1)]
	# Without stones his ropes come one after the other, at the same pace.
	if string >= 0 and (_stands or ropes_running == 0 or not _has_stones(w)):
		_throw_rope(w, string, at, v)
		ropes_running += 1
		if _stands and ropes_running >= 2:
			pause = press_s
	elif _still <= 0.65 and _has_stones(w):
		_drop_stone(w, at, v)
		ropes_running = 0
		warn = BALLAST_WARN
	else:
		return
	_reload = warn + pause


# Does the ball stand? Only one that has been down for a while can, and only rolling on for a while ends it.
func _watch_pace(pace: float, delta: float) -> void:
	_still = _still + delta if pace < CREEPS_MPS and _down >= down_s else 0.0
	_rolls = _rolls + delta if pace > ROLLS_MPS else 0.0
	if not _stands:
		_stands = _still >= STANDS_S
	elif _rolls >= ROLLS_S or _down < down_s:
		_stands = false
		_reload = maxf(_reload, between_s[clampi(cuts() - 1, 0, 1)] + (0.0 if _hazards.is_empty() else PLUCK_WARN))


# What the empty hook does is heard: it stops with a clank, rattles as he shakes it, and goes up on its chain.
func _step_reach(w, at: Vector3, v: Vector3, delta: float) -> void:
	var hook := _view.empty_hook()
	if not hook.up():
		return
	var near: Vector3 = at.move_toward(hook.place(), FALL_HEARD_M)
	match hook.advance(delta, w.global_transform * CHAIN_AT, at, v):
		"stops":
			_sound(w, "hook_slack", near, 0.62, "slammed", 11.0)
			_sound(w, "chain_crash", near, 1.25, "slammed", 12.0)
		"shaken":
			_sound(w, "hook_slack", near, 0.85, "slammed", 11.0)
			_sound(w, "grown_rattle", near, 0.7, "slammed", 14.0)
		"hauled":
			_sound(w, "chain_crash", near, 1.6, "slammed", 8.0)


# What his eye looks at instead of the ball, or INF.
func gaze() -> Vector3:
	return _view.empty_hook().place() if _view.empty_hook().up() else Vector3.INF


func _throw_rope(w, string: int, at: Vector3, v: Vector3) -> void:
	var lane := whip_mark(_view, w.terrain, string, at, v)
	lane.name = "Pluck%d" % (string + 1)
	_mark(lane, "pluck", PLUCK_WARN, string)
	_view.throw_lash(lane.center, lane.dir, w.terrain, PLUCK_WARN)
	plucks += 1
	# The far drum can be beyond the audio pool's range. Let the string
	# ring beside the pilot, still in the direction of the plucked foot.
	_twang(w, lane, at, 1.0)
	_next_string = _next_rope(string)


func _twang(w, lane: Node3D, at: Vector3, higher: float) -> void:
	_sound(w, "line_twang", at.move_toward(lane.center, HEARD_M), (0.85 if cuts() == 1 else 1.28) * higher, "threat_lane")


func _drop_stone(w, at: Vector3, v: Vector3) -> void:
	stones += 1
	var ring := ballast_mark(_view, w.terrain, at, v)
	_mark(ring, "ballast", BALLAST_WARN)
	var way := _way_of(v)
	var spot: Vector3 = ring.center + way * STONE_AHEAD
	spot.y = w.terrain.height(spot.x, spot.z)
	_view.drop_ballast(spot, way, BALLAST_WARN)
	# The line it hung on parts high up, over the place where it will land. Then the ground is marked.
	_sound(w, "zipline_snap", at.move_toward(spot + Vector3.UP * Moorings.Ballast.DROP_M, HEARD_M), 0.8, "threat_instant")
	_sound(w, "warn_tether", ring.center, 1.3)


func _mark(mark: Node3D, kind: String, seconds: float, string_index := -1) -> void:
	_hazards.append({"mark": mark, "kind": kind, "seconds": seconds, "age": 0.0, "index": string_index, "tight": false})


func _step_marks(w, at: Vector3, v: Vector3, delta: float) -> void:
	for i in range(_hazards.size() - 1, -1, -1):
		var row := _hazards[i]
		var mark = row.mark
		row.age += delta
		var t := minf(1.0, row.age / row.seconds)
		mark.set_progress(t)
		if row.kind == "pluck":
			_view.pluck(row.index, mark.dir, t)
			if not row.tight and row.age >= row.seconds - Moorings.Lash.TIGHT_S:
				row.tight = true
				_twang(w, mark, at, TIGHTER)
		if t < 1.0:
			continue
		var spot := _break_on(w, row, at, v)
		if mark.contains(at):
			struck[row.kind] += 1
		# A blow takes health and nothing else: even a small hop would cost a ball in a hard turn its line.
		w.landed_attack = ATTACK_IDS[row.kind]
		if not mark.contains(at) or w.deal_big_hit(Vector3.ZERO):
			_sound(w, "womp", spot, 0.85)
		w.landed_attack = ""
		_erase(i)


# The stone bursts where it falls. The rope lashes the ground along its whole length, and dust flies where the ball is.
func _break_on(w, row: Dictionary, at: Vector3, v: Vector3) -> Vector3:
	var way := _way_of(v)
	var spot: Vector3 = row.mark.center + way * STONE_AHEAD
	if row.kind == "pluck":
		var along: Vector3 = row.mark.dir
		spot = row.mark.center + along * clampf((at - row.mark.center).dot(along), 0.0, row.mark.length)
	spot.y = w.terrain.height(spot.x, spot.z)
	_view.burst(row.kind, spot, row.mark.dir, way, w.terrain)
	return spot


static func _way_of(v: Vector3) -> Vector3:
	var flat := v.slide(Vector3.UP)
	return flat.normalized() if flat.length() > 1.0 else Vector3.BACK


# What lies on the ground just now and will fall.
func marks() -> Array:
	return _hazards.map(func(row: Dictionary) -> Node3D: return row.mark)


func _erase(i: int) -> void:
	var row := _hazards[i]
	if row.kind == "pluck":
		_view.pluck(row.index, Vector3.ZERO, 1.0)
	if is_instance_valid(row.mark):
		row.mark.queue_free()
	_hazards.remove_at(i)


func _clear_marks() -> void:
	_view.call_back()
	while not _hazards.is_empty():
		_erase(_hazards.size() - 1)


func _sound(w, sound: String, point: Vector3, pitch: float, kind := "slammed", db := 0.0) -> void:
	var audio = _audio(w)
	if audio != null:
		audio.play_at(kind, point, db, pitch, "SFX", sound)


func _audio(w):
	var root = w.fleet.ctx.root if w.fleet != null and w.fleet.ctx != null else null
	return root.presentation.audio if root != null and root.presentation != null else null


func view() -> Node3D:
	return _view


func threats() -> int:
	return _hazards.size()


func chunk_count() -> int:
	return FEET.size()


func mooring_route() -> Dictionary:
	return {"done": hits == FEET.size(), "gone": gone.duplicate(), "hits": hits, "open": open(), "feet": FEET}
