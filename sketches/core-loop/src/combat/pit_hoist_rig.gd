extends Node3D

# The iron and timber of the Pit hoist: a ramp and an ore skip on each bearing, the grated deck over the shaft,
# and the cage the Warden rides. The ball rolls on these bodies. The rig reads the ball and never writes to it.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Spill := preload("res://src/combat/pit_spill.gd")
const Answer := preload("res://src/combat/pit_answer.gd")
const Augments := preload("res://src/movement/augments.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const CageYard := preload("res://src/combat/pit_cage_yard.gd")
const CageOut := preload("res://src/combat/pit_cage_out.gd")
const Harness := preload("res://src/combat/pit_harness.gd")
const ClearViewProps := preload("res://src/movement/clear_view_props.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

# What lies over the shaft is in this group for as long as it does.
const COVERS := "shaft_cover"
# What turns and jolts the drawn headframe is in this one (src/world/park/headframe_rig.gd).
const HEADFRAMES := "headframe_rig"
const HALF_WIDTH := 8.0
const MOUTH := 22.0
const FLARE_FROM := 48.0
const TROUGH := 2.4
const TROUGH_FULL := 50.0
const TROUGH_NONE := FOOT
const BURIED := 0.6
const FOOT := 76.0
const CREST := 40.0
const LIP := 26.0
const CREST_UP := 5.5
# The skip's plate falls this steeply at most, and its lip stands this far clear of the ground.
const CHUTE := 0.7
const LIP_CLEAR := 0.08
const BANK := 1.6
const SHELL := 0.6
# The iron is solid down into the ground. What fills it lies this far under the skin the ball rolls on, so it is never
# felt from above, and reaches this far under the pit floor, deeper than a skip ever comes up.
const FILL_UNDER := 0.7
const FILL_DEEP := 8.0
# Its lengths, metres out. A skip's goes on under the crest of its ramp: ended at the crest, it would push a ball there
# out against the ramp's end wall and hold it, and not up. Past a ramp's last there is no room for a ball under the skin.
const SKIP_FILL := [[LIP, CREST, 46.0]]
const RAMP_FILL := [[CREST, 49.0], [49.0, 58.0], [58.0, 67.0]]
const DECK_RADIUS := 13.0
const DECK_RINGS := 8
const DECK_SIDES := 40
const HATCH := 3.4
const OFF_DECK := 10.0
const LEAVES := 8
const TOUCH := 1.25
# The lens stands this far over the iron, comes no nearer the ball than this to get out of it, and goes back this fast.
const EYE_CLEAR := 0.6
const EYE_NEAR := 3.5
const EYE_RISE := 0.35
const EYE_BACK := 3.0
# Metres a second: the most the guard moves the lens against the ball. The player's own turns are not counted.
const EYE_PACE := 20.0
# Before an edge the lens climbs this steeply: a tipped skip leaves a wall of 4 m at the crest.
const EYE_STEEP := 3.0
const EDGE_IN := 0.01
# Seconds in which the guard lets go of a ball that falls under the plates, and takes hold again.
const EYE_HOLD := 0.2
# Metres in one picture: a ball put somewhere else, and its lens goes along at once.
const EYE_CUT := 4.0
# Metres outside the ramps from which the guard minds the lens.
const EYE_REACH := 15.0
const CLEAR_SECONDS := 0.2
const RAIL := Vector2(0.45, 0.893)
const STEPS := 26
const ACROSS := 8
const STRIPE_PARTS := 12
const STRIPE_LIFT := 0.06
const BAIL_R := (LIP + CREST) * 0.5
const BAIL_OFF := HALF_WIDTH + 0.7
const PENNANT := Vector2(1.8, 2.4)
const PENNANT_OFF := 5.2
# High enough to stand well clear of the crest, so the skip is seen from the foot of its ramp.
const BAIL_UP := 13.0
const BAIL_THICK := 0.55
# The uprights hang from the bar and give way: nothing solid is in them, so a run-up keeps its speed. One in the ball's
# path swings aside by this much room round its middle, from so many seconds before the ball is there, and swings back.
const POST_ROOM := 1.75
const POST_SEES := 0.14
const POST_LEANS_MOST := 0.6
const POST_SPRING := 12.0
const POST_DAMP := 3.5
const LAMP_OFF := BAIL_OFF + BAIL_THICK + 1.7
# A ball that went through the gantry without touching the skip has this long to come down on it. After that the pass
# was worth nothing. Between posts, a little beside them or over the bar: all of it is a try.
const PASS_WAIT := 0.12
const PASS_WIDE := BAIL_OFF + 5.0
# So far beside the posts it is still a try for a ball that was on its way to this skip.
const PASS_AIMED := 24.0
# The hook's sign stands this far out from the middle of the cage on the ball's side, this high over the deck.
const HOOK_OUT := 5.5
const HOOK_UP := 6.5
const PASS_HIGH := BAIL_UP + 14.0
const PASS_JUMP := 6.0
const PASS_TOUCHED := 1.0
# Iron splices on a skip's ropes. They run down past the ball this many metres for each metre the skip drops.
const SPLICES := 8
const SPLICE_GAP := 3.5
const SPLICE_RUN := 6.0
# Where the pieces of a falling load hang and how big each is, 0.5 to 1.5 m across.
const LOAD := [[Vector3(0.0, 0.0, 0.0), 0.75], [Vector3(1.8, 0.7, 0.2), 0.55], [Vector3(-1.7, -0.3, 0.6), 0.65],
	[Vector3(0.4, 1.9, -0.9), 0.45], [Vector3(-0.8, 1.2, 1.5), 0.35], [Vector3(0.9, -1.0, 1.6), 0.5],
	[Vector3(0.2, -0.4, -2.0), 0.6], [Vector3(-1.4, 2.3, -0.5), 0.25], [Vector3(1.5, -1.6, -1.1), 0.3]]
const LOG_WIDE := 1.2
const LOG_TO := 70.0
const POSTS := 7
const ORE_ON_LANE := 0.1
const ORE_GAP := 1.35
# The place to slam: a round iron plate in the slope with a cream ring on it and cream rays round it. Its middle, metres
# out, and its half size up the ramp and across. Long up the slope, so that it looks round from the foot.
const PLATE_AT := 52.5
const PLATE_HALF := Vector2(7.2, 3.9)
const PLATE_UP := 0.14
const PLATE_PARTS := 48
# In shares of that half size: the cream spot, the ring, the rays, and how far the plate keeps clear of ore.
const PLATE_SPOT := 0.24
const PLATE_RING := Vector2(0.5, 0.74)
const PLATE_RAYS := Vector2(1.13, 1.58)
# The iron rim counts the slams: each closes its part of a cream ring there, in this time from end to end.
const PLATE_COUNT := Vector2(0.78, 0.97)
const COUNT_PARTS := 24
const COUNT_SECONDS := 0.4
# A slam that counts, wherever on the ramp it landed, stamps the plate: it springs up, goes down hard, and stays bright so long.
const STAMP_SECONDS := 1.0
const STAMP_UP := 0.9
const STAMP_UP_S := 0.12
const STAMP_DOWN_S := 0.26
const STAMP_BRIGHT := 0.9
# He drops for it and is caught by his rope: he dips this deep and comes back, this many times, on the place where he stops.
const CATCH_DIP := 0.42
const CATCH_SECONDS := 0.7
const CATCH_HZ := 3.5
# The moment he breaks is held this long.
const BREAK_HELD := 2.0
# What is drawn of him under and over his cage's floor: from, to, and how far out.
const FALLEN: Array[Vector3] = [Vector3(-7.7, -7.0, 2.8), Vector3(-7.0, -5.2, 3.6), Vector3(-5.2, -1.0, 4.0), Vector3(-1.0, Hoist.LEVEL + 2.0, HATCH - 0.5)]
const PLATE_CLEAR := 1.72
const RAYS := 12
enum { RAYS_PAINT, RING_PAINT, IRON_PAINT }
const RAY_SHARE := 0.55
# The sign's tip stands this high over the middle of the plate.
const TIP_UP := 1.5
# A ball behind the skip, or beside the ramp and not yet so far out, has the plate on the far side of the heap: it is led
# to a place this far out and this far beside the foot first.
const ROUND_UNTIL := 58.0
const COMES_IN := 2.0
const ROUND_AT := Vector2(FOOT, MOUTH + 2.0)
# Where the cable from the plate ends beyond the edge of the slope, and in how many steps it follows it.
const CABLE_OUT := 0.9
const CABLE_STEPS := 6
# A ball further in than this has the lower half of a ramp behind it.
const CLIMB_FROM := (CREST + FOOT) * 0.5
const ROADS_AT_ONCE := 450.0
const SLAM_HIGH := 5.0
# A fast ball lands past the lip of the skip it flew over. The slam's own shock still strikes the plate from there.
const SLAM_PAST := Augments.SLAM_RADIUS
# A ball this far over the iron, measured to its middle, is still on its way up a ramp.
const CLIMB_HIGH := 2.5
const PROP_RADIUS := 0.8
const PROP_SIGN := 3.5
const PROP_GAP := 1.2
const PROP_REACH := PROP_GAP + PROP_RADIUS + TOUCH
const SPLINTERS := 9
# A slam this near the middle of the deck is a blow on the prop: the hole and the planks right round it.
const PROP_SLAM := HATCH + 3.6
# The straight ways in to the props, one in so many degrees, looked at from this far out to this near with a ball that has
# this much more room round it. A ball whose way a foot of the tower or a skip stands in is led to the next free one, so
# far out, and so many ways into a broad gap at the most.
const WAY_DEG := 3
const WAY_FROM := 32.0
const WAY_TO := 5.0
const WAY_STEP := 1.5
const WAY_ROOM := 0.5
const WAY_AT := Vector2(23.0, 30.0)
const WAY_IN := 4
const WAYS_A_STEP := 6
# The planks jump this far when the prop is hit.
const JOLT := 0.45
const JOLT_SECONDS := 0.45
const PIECE_SECONDS := 2.4
# A timber breaks into so many logs, which tumble: whole it would stand in the ground like a post while it sinks.
const LOGS := 4
# In the last seconds that he lies open his rope strains: he jerks up this far, so often in a second, and his bars lose their
# colour in the same beat.
const LAST_SECONDS := 2.0
const STRAIN_UP := 0.4
const STRAIN_HZ := 2.5
const STRAIN_PALES := 0.8
# What hangs round the lens is not drawn nearer to it than this, while it is within so far of his cage's middle, and
# this much further out not at all. His bars reach this far down.
const LENS_CLEARS := 9.0
const LENS_IN := 4.6
const LENS_BY := 2.0
const LENS_DOWN := 9.5
# A ball that loses this much of its speed in one step has run into something hard. Nothing it does by itself comes near it.
const KNOCK := 6.0
# He hangs this far under the floor of his cage, the top of his head measured, and his lamp stands this far over that.
const RIDER_UNDER := Hoist.LEVEL - 3.2
const RIDER_TALL := 1.6
const EYE_OVER_HIM := 2.4
# He drops out from under his lamp: with him on the deck it is held up on his cage, clear of all of him, and a little further out.
const EYE_OVER_OPEN := 7.6
const EYE_OUT := 1.4
# A ball nearer than the first distance could strike him with something: there he is drawn where he can be struck, but for
# this much. Past the second one he swings as he likes. No lock of the player's reaches further than 42 m.
const FREE_SWING := Vector2(58.0, 72.0)
const BOUND_SWING := 0.45
# The lid that covers the hole in the deck while he hangs over it.
const LID_THICK := 0.3
# The roof of the cage stands open this far once its lid has sprung.
const ROOF_AJAR := 0.4
# From how near on the sign on the cage begins to come down from its roof, and by when it is down.
const MARK_NEAR := Vector2(28.0, 60.0)
# Met this near its middle, that cage swings off to the same side every time.
const MIDDLE := 0.3
# How far round a ramp's edge, and how far round the shaft, such a knock belongs to the ramp or to the tower.
const KNOCK_ROOM := 9.0
const TOWER_REACH := 26.0
const TOWER := 100
const NOBODY := -1
# The ramp to strike takes this long to put on its cream and to lose it.
const CALL_SECONDS := 0.5
# Its plate flares when a blow went wrong elsewhere, and beats for a player who has not found the ramp.
const FLARE_SECONDS := 1.0
const FLARE := 0.5
const BEAT := 0.25
const BEAT_HZ := 1.5
# The tower's lamp: how high in the headframe it hangs, how long the arm is that swings it round towards the ball, how
# fast it turns and how long a look round takes.
const EYE_UP := 21.0
const EYE_ARM := 3.6
const EYE_TURNS := 4.0
# After a ram on the cage it turns quicker: there is a second in which to be seen.
const EYE_HURRIES := 9.0
# His window: a dark pupil that is ahead of the lamp's own turn, and two lids that all but shut when he is struck.
const PUPIL := 0.8
const PUPIL_ROOM := Vector2(1.2, 0.35)
const PUPIL_LEADS := 3.0
const LID := 1.1
const LIDS_OPEN := 2.1
const LIDS_WINCE := 0.6
const WINCES := Vector2(0.5, 1.1)
const LOOKS_SECONDS := 1.2
# What has to be in the picture for the tower to be seen.
const TOWER_SEEN := 22.0
const SPILLS := 6
const SHEDS := 9
const SHED_ROCK := Vector2(0.45, 0.95)
const PIECE_FALL := 26.0

var skips: Array[AnimatableBody3D] = []
var bearings: Array[Vector3] = []
var deck: StaticBody3D
var _beaten := false
var cage: Node3D
var props: Array[MeshInstance3D] = []
var _worn: Array[Array] = []
var ground: Ground
# The dish the deck sits in. Only the layout's own bowl row sets the depth, so iron and ground cannot disagree.
# Unread, it stays flat: there is no depth to guess.
var dish_depth := 0.0
var dish_radius := 35.0

var _lip_up := 0.0
var _chute := CHUTE

var _hoist: Hoist
var _look := Look.new()
var _open_paints := {}  # A ramp or a skip between the lens and the ball opens round the ball.
var _clear: Array[float] = []
var _armed: Array[bool] = []
var _last_velocity := Vector3.ZERO
var _prop_clear := 0.0
var _log: Mesh
var _cage_paints: Array[StandardMaterial3D] = []
var _lens_cleared := 0.0
var _last := 0.0
# How near each way is blocked, INF for a free one. Looked at a few in a step.
var _ways: Array[float] = []
var _jolted := INF
var _ropes: Array[Array] = []
var _splices: Array[Array] = []
var _cage_rope: MeshInstance3D
var _gantries: Array[Node3D] = []
var _posts: Array[Dictionary] = []
var _ball_of: Object
var _answer := Answer.new()
var _last_ball := Vector3.INF
var _passed := -1
var _pass_left := 0.0
var _leaves: Array[MeshInstance3D] = []
var _pieces: Array = []
var _roof: MeshInstance3D
var _frame: MeshInstance3D
var _yard: CageYard
# How far off his shaft he and his cage are on his last way.
var cast := Vector3.ZERO
var lean := Basis.IDENTITY
var _harness: Harness
var _hole_lid: MeshInstance3D
var _strike_cage := false
var _ajar := 0.0
var _camera: Object
var _outer := Callable()
var _eye_share := 1.0
var _eye_off := Vector3.INF  # From the ball, as the lens looks: a turn of the view does not change it.
var _eye_ball := Vector3.INF
var _eye_hold := 1.0
var _strikes: Array[Dictionary] = []
var _since_caught := INF
var _since_broken := -1.0
var _called := -1
var _louder := false
var _flared := INF
var _beat := 0.0
var _knock_from := Vector3.ZERO
var _eye: Node3D
var _eye_lit := false
var _pupil: Node3D
var _lids: Array[MeshInstance3D] = []
var _since_struck := INF
# Where his lamp looks, apart from what a ram has just knocked it aside by.
var _gaze := Quaternion.IDENTITY
var _looked := INF
var _shards := 0


# What a mark or a drone should stand on near the hoist: the land, the ramps, the skips and the deck.
class Ground:
	extends RefCounted

	var terrain: Object
	var rig: WeakRef

	func _init(terrain_ref: Object, rig_ref: Object) -> void:
		terrain = terrain_ref
		rig = weakref(rig_ref)

	func height(x: float, z: float) -> float:
		var land: float = terrain.height(x, z)
		var iron: Object = rig.get_ref()
		return maxf(land, iron.surface(x, z)) if iron != null else land


# Height of the running surface above the pit floor, `r` metres out from the shaft, with the skip up.
func profile(r: float) -> float:
	if r >= FOOT:
		return 0.0
	if r >= CREST:
		var t := (FOOT - r) / (FOOT - CREST)
		return CREST_UP * t * t * (3.0 - 2.0 * t)
	return maxf(_lip_up, CREST_UP - (CREST - r) * _chute)


# The lane is wide at its mouth and hollow from its foot on, a trough at its top, so a ball that drifts is carried back to the middle.
# A skip is hollow at the crest and flat at its lip: from the shaft a ball rolls onto it over the whole width.
static func half_width(r: float) -> float:
	return lerpf(HALF_WIDTH, MOUTH, smoothstep(FLARE_FROM, FOOT, r))


# Height above the pit floor at `off` metres to the side of the lane's middle. Past the edge it is a bank down to the
# ground on both sides: solid all round, so a ball from the side rolls over it and none can get underneath.
func lane_height(r: float, off: float) -> float:
	var half := half_width(r)
	var u := minf(1.0, absf(off) / half)
	var rim := TROUGH * (1.0 - smoothstep(TROUGH_FULL, TROUGH_NONE, r)) * clampf((r - LIP) / (CREST - LIP), 0.0, 1.0)
	return profile(r) + rim * u * u - maxf(0.0, absf(off) - half) / BANK


func land(r: float) -> float:
	return dished(r) - dish_depth if r < dish_radius else 0.0


# The deck keeps the dish's own curve, so a ball rolls over it as over the ground.
func dished(r: float) -> float:
	return dish_depth * (r / dish_radius) * (r / dish_radius)


func normal_at(r: float, bearing: Vector3) -> Vector3:
	var slope := (profile(r + 0.25) - profile(r - 0.25)) / 0.5
	return (Vector3.UP - bearing * slope).normalized()


# `at` is the middle of the deck, on its surface. `terrain` answers for heights. A caller whose `terrain` is the
# stand-in combat hands its bodies gives `park` too: the stand-in has no layout to read.
func build(at: Vector3, bearings_deg: Array, terrain: Object, hoist: Hoist, park: Object = null) -> void:
	name = "PitHoist"
	global_position = at
	_hoist = hoist
	ground = Ground.new(terrain, self)
	_read_dish(park if park != null else terrain, at)
	_lip_up = land(LIP) + LIP_CLEAR
	_chute = minf(CHUTE, (CREST_UP - _lip_up) / (CREST - LIP))
	for deg in bearings_deg:
		_build_lane(float(deg))
	_build_deck()
	_build_cage()
	_build_answer()
	_build_eye()
	pose()
	add_to_group(COVERS)
	add_to_group(ChaseCamera.FILLED_RAMP)
	add_to_group(ScreenCards.FALLING)


# The narrowest bowl of the layout round the headframe is the machine's own: a wider one is the mine itself.
# Iron built on a guessed dish misses the ground by metres, so a layout with no such row is said aloud.
func _read_dish(park: Object, at: Vector3) -> void:
	var map: Object = park.map() if park.has_method("map") else null
	var rows: Array = map.park["park_rows"] if map != null and map.has_method("warden_spec") and map.ok else []
	var narrowest := INF
	for row: Dictionary in rows:
		var wide := float(row["size"][0]) * 0.5
		if row["element"] == "bowl" and wide < narrowest and Vector2(at.x - row["at"][0], at.z - row["at"][1]).length() < wide:
			narrowest = wide
			dish_radius = wide
			dish_depth = float(row["size"][1])
	if narrowest == INF:
		push_error("pit hoist: no bowl row of the layout covers the headframe at %s; the dish is unread and the iron is built on a flat floor" % at)


# A ramp is a shell, and a lens inside it touches nothing that would push it out. The camera's own
# last word on where the eye stands is kept out of the iron here. Aim and view direction are not touched.
func watch(camera: Object) -> void:
	if camera == null:
		return
	_camera = camera
	_outer = camera.channel
	camera.channel = keep_eye_out


func _exit_tree() -> void:
	if is_instance_valid(_camera) and _camera.channel == keep_eye_out:
		_camera.channel = _outer


# `eye` drawn back along its line to the ball until it looks at the ball over the iron. It slides there and back.
func keep_eye_out(eye: Vector3, ball: Vector3, looks: Vector3) -> Vector3:
	if _outer.is_valid():
		eye = _outer.call(eye, ball, looks)
	var cut := not _eye_ball.is_finite() or _eye_ball.distance_to(ball) > EYE_CUT
	_eye_ball = ball
	if Vector2(ball.x - global_position.x, ball.z - global_position.z).length() > FOOT + EYE_REACH or absf(looks.normalized().y) > 0.99:
		_eye_ball = Vector3.INF
		return eye
	var delta := get_process_delta_time()
	# A ball in the shaft or under the plates is not one the iron can be kept clear of.
	var under := ball.y < surface(ball.x, ball.z) - 0.5
	_eye_hold = (0.0 if under else 1.0) if cut else move_toward(_eye_hold, 0.0 if under else 1.0, delta / EYE_HOLD)
	var share := 1.0 if under else _clear_share(ball, eye)
	_eye_share = share if cut or share < _eye_share else lerpf(_eye_share, share, 1.0 - exp(-EYE_BACK * delta))
	var facing := Basis.looking_at(looks)
	var off := (_over_iron(ball.lerp(eye, _eye_share)) - ball) * facing
	if cut:
		_eye_off = off
		return _over_iron(ball + facing * off)
	# Where the iron lifts it as well, the lens goes a shorter way along, and climbs first.
	var most := EYE_PACE * delta
	var way := (off - _eye_off).limit_length(most)
	var next := _eye_off
	for k in 4:
		next = (_over_iron(ball + facing * (_eye_off + way)) - ball) * facing
		if next.distance_to(_eye_off) <= most * 1.2:
			break
		way *= 0.5
	_eye_off = next
	return ball + facing * next


# Lifted clear of the iron below it, and of the edge of iron it is about to meet.
func _over_iron(at: Vector3) -> Vector3:
	var top := surface(at.x, at.z)
	for out in bearings:
		var r := (at - global_position).dot(out)
		for edge: float in [LIP + EDGE_IN, CREST - EDGE_IN, CREST + EDGE_IN]:
			var off := edge - r
			top = maxf(top, surface(at.x + out.x * off, at.z + out.z * off) - absf(off) * EYE_STEEP)
	return Vector3(at.x, maxf(at.y, lerpf(at.y, top + EYE_CLEAR, _eye_hold)) if top > -INF else at.y, at.z)


func _clear_share(ball: Vector3, eye: Vector3) -> float:
	var nearest := minf(1.0, EYE_NEAR / maxf(ball.distance_to(eye), 0.01))
	var share := 1.0
	while share > nearest:
		var at := ball.lerp(eye, share)
		var lifted := _over_iron(at).y
		var rise := lifted - at.y
		at.y = lifted
		if rise <= Vector2(at.x - ball.x, at.z - ball.z).length() * EYE_RISE and _sees(at, ball):
			return share
		share -= 0.1
	return nearest


func _sees(eye: Vector3, ball: Vector3) -> bool:
	for k in range(1, 9):
		var at := ball.lerp(eye, k / 8.0)
		if at.y < surface(at.x, at.z):
			return false
	return true


func _build_lane(deg: float) -> void:
	var out := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(deg))
	bearings.append(out)
	var ramp := StaticBody3D.new()
	ramp.name = "Ramp%d" % int(deg)
	_plate(ramp, out, CREST, FOOT, _look.spoil())
	var logs := Look.view(Look.skin(_timbers(out), true), _look.edge_log())
	ramp.add_child(logs)
	var cream := Look.view(Look.skin(_plate_paint(out, RAYS_PAINT)), _look.plate_cream())
	var ring := Look.view(Look.skin(_plate_paint(out, RING_PAINT)), _look.plate_cream())
	var plate := Node3D.new()
	plate.name = "StrikePlate"
	plate.add_child(cream)
	plate.add_child(ring)
	var count := Look.view(null, _look.plate_cream())
	plate.add_child(count)
	var notches := Look.view(Look.skin(_count_paint(out, 0, true)), _look.plate_cream())
	plate.add_child(notches)
	plate.add_child(Look.view(Look.skin(_plate_paint(out, IRON_PAINT)), _look.dark_iron()))
	ramp.add_child(plate)
	var bare: Array[Transform3D] = []
	bare.assign(_ore_places(out).filter(func(place: Transform3D) -> bool: return not _on_plate(out, place.origin, PLATE_CLEAR)))
	for heap in Look.stones(bare, _look.ore()):
		ramp.add_child(heap)
	ClearViewProps.mark(ramp, _open_paints)
	_strikes.append({"logs": logs.material_override, "cream": cream.material_override, "ring": ring.material_override, "plate": plate, "share": 0.0,
		"count": count, "notches": notches, "closed": 0.0, "arcs": range(COUNT_PARTS + 1).map(func(k: int) -> Mesh: return Look.skin(_count_paint(out, k)) if k > 0 else null)})
	_place(ramp)
	var skip := AnimatableBody3D.new()
	skip.name = "Skip%d" % int(deg)
	_plate(skip, out, LIP, CREST, _look.painted_steel(), _look.skip_iron())
	_dress_skip(skip, out)
	ClearViewProps.mark(skip, _open_paints)
	_place(skip)
	skips.append(skip)
	_clear.append(CLEAR_SECONDS)
	_armed.append(true)
	var ropes := []
	for hand in 2:
		var rope := Look.view(Look.drum(Look.ROPE_RADIUS, 1.0, 6), _look.rope())
		add_child(rope)
		ropes.append(rope)
	_ropes.append(ropes)
	var splices := []
	for k in SPLICES * 2:
		var splice := Look.view(Look.drum(Look.ROPE_RADIUS * 2.6, 0.9, 8), _look.cream())
		add_child(splice)
		splices.append(splice)
	_splices.append(splices)


# A log along each edge of the heap that climbs with it, and raked posts under the logs that grow towards the crest: from
# the side they are what says ramp. The slope itself carries nothing but the plate, which must not look like steps.
func _timbers(out: Vector3) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for hand in [-1.0, 1.0]:
		var edge := range(STEPS + 1).map(func(k: int) -> Vector3:
			var r := lerpf(CREST, LOG_TO, float(k) / STEPS)
			return _lane_point(out, r, half_width(r) * hand))
		Look.beam(faces, edge, LOG_WIDE, 0.7, Vector3.UP)
		for k in POSTS:
			var r := lerpf(CREST + 0.6, LOG_TO, float(k) / POSTS)
			var half := half_width(r)
			var foot := _lane_point(out, r, hand * (half + _fall(out, r, hand) * BANK))
			Look.beam(faces, [_lane_point(out, r, hand * half), foot], 0.55, 0.55, out)
	return faces


# One paint's parts of the strike plate, laid on the slope in one skin: the rays, the spot and the ring, or the iron.
func _plate_paint(out: Vector3, paint: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var bands: Array = {RING_PAINT: [Vector2(0.0, PLATE_SPOT), PLATE_RING], IRON_PAINT: [Vector2(PLATE_SPOT, PLATE_RING.x), Vector2(PLATE_RING.y, 1.0)]}.get(paint, [])
	for band: Vector2 in bands:
		for k in PLATE_PARTS:
			_plate_patch(faces, out, band, TAU * k / PLATE_PARTS, TAU * (k + 1) / PLATE_PARTS)
	if paint == RAYS_PAINT:
		var half := TAU / RAYS * RAY_SHARE * 0.5
		for k in RAYS:
			var middle := TAU * (k + 0.5) / RAYS
			for part in 4:
				_plate_patch(faces, out, PLATE_RAYS, middle + half * (part * 0.5 - 1.0), middle + half * (part * 0.5 - 0.5))
	return faces


# The first `parts` of the ring that counts the slams, or the notches between its shares.
func _count_paint(out: Vector3, parts: int, notches := false) -> PackedVector3Array:
	var faces := PackedVector3Array()
	if notches:
		for k in Hoist.SHARES:
			var at := TAU * k / Hoist.SHARES
			_plate_patch(faces, out, Vector2(PLATE_RING.y, 1.0), at - 0.05, at + 0.05)
	for k in parts:
		_plate_patch(faces, out, PLATE_COUNT, TAU * k / COUNT_PARTS, TAU * (k + 1) / COUNT_PARTS)
	return faces


# How many slams the plate shows as done for the piece that stands now.
func shares_closed(i: int) -> int:
	return floori(float(_strikes[i]["closed"]) * _hoist.shares() + 0.01)


func _step_count(row: Dictionary, delta: float) -> void:
	var goal := float(_hoist.shares_done()) / _hoist.shares()
	row["closed"] = goal if goal < row["closed"] else move_toward(row["closed"], goal, delta / COUNT_SECONDS)
	row["count"].mesh = row["arcs"][roundi(row["closed"] * COUNT_PARTS)]
	row["notches"].visible = _hoist.shares() > 1


func _plate_patch(faces: PackedVector3Array, out: Vector3, band: Vector2, from: float, to: float) -> void:
	var parts := maxi(1, ceili((band.y - band.x) / 0.2))
	for j in parts:
		var near := lerpf(band.x, band.y, float(j) / parts)
		var far := lerpf(band.x, band.y, float(j + 1) / parts)
		var quad := [[near, from], [far, from], [far, to], [near, to]].map(func(at: Array) -> Vector3:
			return _lane_point(out, PLATE_AT + cos(at[1]) * at[0] * PLATE_HALF.x, sin(at[1]) * at[0] * PLATE_HALF.y) + Vector3.UP * PLATE_UP)
		faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])


# Whether a place on the ramp that runs out along `out` lies within this share of the plate's half size.
func _on_plate(out: Vector3, at: Vector3, share: float) -> bool:
	return Vector2((at.dot(out) - PLATE_AT) / PLATE_HALF.x, at.dot(out.cross(Vector3.UP)) / PLATE_HALF.y).length() < share


# Broken ore over the whole heap: low in the lane, where the ball rolls, and big and loose down the banks.
func _ore_places(out: Vector3) -> Array[Transform3D]:
	var places: Array[Transform3D] = []
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	var r := CREST + 0.8
	while r < FOOT - 0.6:
		var half := half_width(r)
		var reach := half + minf(_fall(out, r, -1.0), _fall(out, r, 1.0)) * BANK
		var off := -reach
		while off < reach:
			var at := Vector2(r + dice.randf_range(-0.6, 0.6), off + dice.randf_range(-0.6, 0.6))
			var on_bank := absf(at.y) > half + 0.6
			var wide := dice.randf_range(1.0, 1.75) if on_bank else dice.randf_range(0.75, 1.3)
			var stands := dice.randf_range(0.35, 0.6) if on_bank else ORE_ON_LANE
			# None reaches over the crest onto the skip.
			at.x = maxf(at.x, CREST + wide)
			var here := _lane_point(out, at.x, at.y)
			var up := (_lane_point(out, at.x, at.y + 0.2) - here).cross(_lane_point(out, at.x + 0.2, at.y) - here).normalized()
			up = up if up.y > 0.0 else -up
			var turned := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, dice.randf() * TAU)
			places.append(Transform3D(turned * Basis.from_scale(Vector3(wide, stands, wide)), here))
			off += ORE_GAP
		r += ORE_GAP
	return places


# This is the thing to hit: a cream floor with chevrons that say which way it throws you, in an iron skip. It hangs
# from a tall bail whose cream bar shows over the crest and drops with every blow.
func _dress_skip(skip: PhysicsBody3D, out: Vector3) -> void:
	for k in 4:
		skip.add_child(Look.view(Look.skin(_stripe(out, LIP + 1.6 + k * 3.0, 0.8, 0.45)), _look.dark_iron()))
	var side := out.cross(Vector3.UP)
	# The gantry is drawn only: it can dip and shake, and its posts swing out of the ball's way.
	var gantry := Node3D.new()
	gantry.name = "Gantry"
	skip.add_child(gantry)
	_gantries.append(gantry)
	for hand in [-1.0, 1.0]:
		var stands: Vector3 = out * BAIL_R + side * BAIL_OFF * hand
		var foot: float = minf(dish_depth + profile(BAIL_R) - 1.0, _land_at(stands) - BURIED)
		var top: float = dish_depth + profile(BAIL_R) + BAIL_UP
		var hinge := Node3D.new()
		hinge.name = "Post%d" % (0 if hand < 0.0 else 1)
		hinge.position = stands + Vector3.UP * top
		gantry.add_child(hinge)
		hinge.add_child(Look.view(Look.drum(BAIL_THICK, top - foot, 10), _look.gate_iron(), Vector3.DOWN * (top - foot) * 0.5))
		_posts.append({"under": skip, "hinge": hinge, "long": top - foot, "lean": Vector3.ZERO, "speed": Vector3.ZERO, "side": 0.0})
	var bar := Look.view(Look.box(Vector3(BAIL_OFF * 2.0 + BAIL_THICK * 2.0, 1.1, 1.1)), _look.painted_beam())
	bar.transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), bail_top(out, 0.0))
	gantry.add_child(bar)


# The lamp stands out beside one end of the bar, clear of a ball that skims over it. The arrow hangs under the bar's
# middle, over the head of a ball on the skip.
func _build_answer() -> void:
	_answer.name = "Answer"
	add_child(_answer)
	var lamps: Array[Transform3D] = []
	var arrows: Array[Transform3D] = []
	for out in bearings:
		var side := out.cross(Vector3.UP)
		lamps.append(Transform3D(Basis(side, Vector3.UP.cross(side), Vector3.UP), bail_top(out, 0.0) + side * LAMP_OFF))
		arrows.append(Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), bail_top(out, 0.0) + Vector3.DOWN * 2.6))
	_answer.build(_gantries, lamps, arrows, _track_point, Vector3.UP * (dished(Answer.RING_OUT) + 0.1), _look.dark_iron())


# The Warden's own lamp: he is the tower, and it looks at the ball. A lit pane in a broad dark frame under a deep hood, to be
# seen as an eye from the foot of the ramps, with nothing round on it, for what is round and light is there to be hit.
func _build_eye() -> void:
	_eye = Node3D.new()
	_eye.name = "Eye"
	_eye.position = Vector3.UP * EYE_UP
	add_child(_eye)
	var head := Vector3.BACK * EYE_ARM
	for part: Array in [[Vector3(0.6, 0.6, EYE_ARM), head * 0.5], [Vector3(6.0, 4.2, 2.2), head], [Vector3(6.6, 0.45, 4.4), head + Vector3(0.0, 2.3, 1.0)]]:
		_eye.add_child(Look.view(Look.box(part[0]), _look.dark_iron(), part[1]))
	for part: Array in [["Lit", Look.cold_eye()], ["Dark", _look.dark_glass()]]:
		var glass := Look.view(Look.box(Vector3(4.4, 2.6, 0.2)), part[1], head + Vector3.BACK * 1.15)
		glass.name = part[0]
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_eye.add_child(glass)
	var front := head + Vector3.BACK * 1.32
	_pupil = Look.view(Look.drum(PUPIL, 0.1, 20), _look.dark_iron(), front)
	_pupil.basis = Basis(Vector3.RIGHT, PI * 0.5)
	_eye.add_child(_pupil)
	for hand in 2:
		var lid := Look.view(Look.box(Vector3(4.7, LID, 0.16)), _look.dark_iron(), front + Vector3.BACK * 0.14)
		_eye.add_child(lid)
		_lids.append(lid)
	_pose_lids()
	watch_ball(false)


# From when he has something to say his lamp burns and follows the ball. While he lies open it is dark.
func watch_ball(on: bool) -> void:
	_eye_lit = on
	_eye.get_node("Lit").visible = on
	_eye.get_node("Dark").visible = not on


# His lamp looks round once, at the ramp that was hit.
func look_round() -> void:
	_looked = 0.0


func eye_at() -> Vector3:
	return _eye.global_position


# How far off the ball his lamp points, in radians.
func eye_off(ball: Vector3) -> float:
	return _eye.global_basis.z.angle_to(ball - _eye.global_position)


func eye_lit() -> bool:
	return _eye_lit


# The player's pennants under the bar of every gantry, one to each side of the arrow: nobody sits on these skips any more.
func own_skips() -> void:
	for i in bearings.size():
		var side: Vector3 = bearings[i].cross(Vector3.UP)
		for hand in [-1.0, 1.0]:
			_gantries[i].add_child(_pennant(side, bail_top(bearings[i], 0.0) + side * PENNANT_OFF * hand + Vector3.DOWN * 0.5), true)


# And one on every second side of the cage's roof: the player holds its brake.
func own_cage() -> void:
	for k in 4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0)
		cage.add_child(_pennant(out.cross(Vector3.UP), out * (HATCH + 0.45) + Vector3.UP * Hoist.LEVEL), true)


func _pennant(side: Vector3, at: Vector3) -> MeshInstance3D:
	var cloth := Look.view(Look.pennant(side, PENNANT.x, PENNANT.y), Look.at_lens(_look.own_cloth()), at)
	cloth.name = "Pennant"
	return cloth


# A blow was won on ramp `i`: its plate is stamped and the cage jolts at once, before it comes down for it.
func count(i: int) -> void:
	_strikes[i]["stamped"] = 0.0
	_answer.refuse(Vector3.INF)
	wince()


# How high over its place the plate of ramp `i` is drawn now.
func plate_up(i: int) -> float:
	var age: float = _strikes[i].get("stamped", INF)
	if age >= STAMP_DOWN_S:
		return 0.0
	return STAMP_UP * (sin(PI * 0.5 * age / STAMP_UP_S) if age < STAMP_UP_S else 1.0 - pow((age - STAMP_UP_S) / (STAMP_DOWN_S - STAMP_UP_S), 2.0))


func _stamp_of(i: int) -> float:
	return clampf(1.0 - _strikes[i].get("stamped", INF) / STAMP_SECONDS, 0.0, 1.0)


# His rope has caught him where he hangs now.
func caught() -> void:
	_since_caught = 0.0


func _dip() -> float:
	if _since_caught >= CATCH_SECONDS:
		return 0.0
	return -CATCH_DIP * absf(sin(PI * CATCH_HZ * _since_caught)) * (1.0 - _since_caught / CATCH_SECONDS)


# He has been struck, or what he hangs on has.
func wince() -> void:
	_since_struck = 0.0


# How far his lids stand apart now.
func lids_apart() -> float:
	return lerpf(LIDS_WINCE, LIDS_OPEN, smoothstep(WINCES.x, WINCES.y, _since_struck))


func _pose_lids() -> void:
	var middle := (lids_apart() + LID) * 0.5
	_lids[0].position.y = middle
	_lids[1].position.y = -middle


func _step_eye(delta: float) -> void:
	_looked += delta
	_since_struck += delta
	_pose_lids()
	if not _eye_lit or not _last_ball.is_finite():
		return
	var at := _last_ball
	if _looked < LOOKS_SECONDS and _called >= 0:
		at = crest_mark(_called)
	var hurries := _yard != null and _yard.out.since_ram < CageOut.GLANCE + CageOut.SEES_RAMP
	if hurries and _yard.out.sees_ramp():
		at = plate_mark(0)
	var way := at - _eye.global_position
	if way.slide(Vector3.UP).length() < 0.5:
		return
	var goal := Basis.looking_at(-way.normalized()).get_rotation_quaternion()
	_gaze = _gaze.slerp(goal, 1.0 - exp(-(EYE_HURRIES if hurries else EYE_TURNS) * delta))
	_eye.quaternion = Quaternion(Vector3.UP, _yard.out.jolt() if _yard != null else 0.0) * _gaze
	var ahead := _eye.quaternion.inverse() * way.normalized() * PUPIL_LEADS
	_pupil.position.x = clampf(ahead.x, -PUPIL_ROOM.x, PUPIL_ROOM.x)
	_pupil.position.y = clampf(ahead.y, -PUPIL_ROOM.y, PUPIL_ROOM.y)


# Whether the camera has the tower in its picture, from its lamp down to the ramps.
func tower_in_picture() -> bool:
	var lens := get_viewport().get_camera_3d()
	return lens == null or lens.is_position_in_frustum(global_position + Vector3.UP * TOWER_SEEN)


# The wheel at the top spins and the whole headframe jolts. Only what is drawn of it moves.
func stir_tower() -> void:
	get_tree().call_group(HEADFRAMES, "stir")


# The ramp to strike now, -1 for none: its plate and its edge logs turn cream. `louder`: nobody has found it yet.
func call_ramp(i: int, louder := false) -> void:
	_called = i
	_louder = louder


# That ramp is the one from this step on, and its plate flares: nothing of it fades in.
func light_ramp(i: int) -> void:
	call_ramp(i)
	_strikes[i]["share"] = 1.0
	flare()
	_step_strikes(0.0)


func plates_shown() -> bool:
	return _strikes.all(func(row: Dictionary) -> bool: return row["plate"].is_visible_in_tree())


# The plate of the ramp to strike flares.
func flare() -> void:
	_flared = 0.0


# 0 for a ramp of bare timber and iron, 1 for the one in cream, and over 1 while its plate flares or beats.
func cream_of(i: int) -> float:
	return _called_share(i) + (_loudness() if i == _called else 0.0) + STAMP_BRIGHT * _stamp_of(i)


# While it answers a slam it keeps its colours, though the thing to strike is already another.
func _called_share(i: int) -> float:
	return maxf(_strikes[i]["share"], minf(1.0, 3.0 * _stamp_of(i)))


func _loudness() -> float:
	return FLARE * maxf(0.0, 1.0 - _flared / FLARE_SECONDS) + (BEAT * (0.5 - 0.5 * cos(_beat * TAU * BEAT_HZ)) if _louder else 0.0)


func _step_strikes(delta: float) -> void:
	_flared += delta
	_beat = _beat + delta if _louder else 0.0
	for i in _strikes.size():
		var row := _strikes[i]
		_step_count(row, delta)
		row["share"] = move_toward(row["share"], 1.0 if i == _called else 0.0, delta / CALL_SECONDS)
		row["stamped"] = row.get("stamped", INF) + delta
		row["plate"].position.y = plate_up(i)
		var share := smoothstep(0.0, 1.0, minf(_called_share(i), 1.0))
		var shown := Vector2(share, cream_of(i))
		if row.get("shown") != shown:
			row["shown"] = shown
			row["logs"].set_shader_parameter("paint", Look.LOG_BARE.lerp(Look.LOG_CALLED, share))
			for mat: ShaderMaterial in [row["count"].material_override, row["notches"].material_override]:
				mat.set_shader_parameter("paint", Look.PLATE_BARE.lerp(Look.PLATE_CALLED, share))
			for part: Array in [["cream", Look.PLATE_CALLED], ["ring", Look.TO_STRIKE]]:
				row[part[0]].set_shader_parameter("paint", Look.PLATE_BARE.lerp(part[1], share) * (1.0 + shown.y - _called_share(i)))


func _step_cage_out(delta: float) -> void:
	if is_instance_valid(_roof) and _roof.get_parent() == cage:
		_roof.basis = _roof.basis.slerp(Basis(Vector3.RIGHT, _ajar), 1.0 - exp(-9.0 * delta))
	if _yard != null:
		_last = _last + delta if _hoist.is_open() and _hoist.open_left <= LAST_SECONDS else 0.0
		_yard.step(delta, _strike_cage, _loudness() if _strike_cage else 0.0, _hoist.is_open() or _hoist.coming(), STRAIN_PALES * strain())
		_harness.step(delta)


# His time is nearly up: he goes back up in LAST_SECONDS or less.
func in_last_seconds() -> bool:
	return _last > 0.0


# How hard his rope pulls at him now, 0 to 1 and back in every beat.
func strain() -> float:
	return 0.5 - 0.5 * cos(TAU * STRAIN_HZ * _last)


func _strained_up() -> float:
	return 0.0 if MotionPrefs.reduced_motion else STRAIN_UP * strain()


# With the lens in his cage the bars round it are not drawn. Those far ahead of it stay.
func clear_lens(eye: Vector3) -> void:
	var local := cage.global_transform.affine_inverse() * eye
	var inside := 1.0 - smoothstep(LENS_IN, LENS_IN + LENS_BY, Vector2(local.x, local.z).length())
	inside *= smoothstep(-LENS_DOWN - LENS_BY, -LENS_DOWN, local.y) * (1.0 - smoothstep(Hoist.LEVEL + Look.CAGE_PITCH, Hoist.LEVEL + Look.CAGE_PITCH + LENS_BY, local.y))
	if inside == _lens_cleared:
		return
	_lens_cleared = inside
	for paint in cage_paints():
		Look.clear_at_lens(paint, LENS_CLEARS * inside)


# All that his cage and his bars are painted with.
func cage_paints() -> Array[StandardMaterial3D]:
	var all := _cage_paints.duplicate()
	if is_instance_valid(_roof):
		all.append(_roof.material_override)
	if _yard != null:
		all.append(_yard.hive().material_override)
	return all


# Whether the cage is painted as the thing to strike now.
func cage_bright() -> bool:
	return _yard != null and _yard.bright()


# Whether he is: from when he drops until he goes up again.
func hive_bright() -> bool:
	return _yard != null and _yard.hive_bright()


# Where the sign stands on a ramp.
func plate_mark(i: int) -> Vector3:
	return global_position + _lane_point(bearings[i], PLATE_AT, 0.0) + Vector3.UP * TIP_UP


# Which side of ramp `i` a ball here has to go round to have its plate in front of it: 1.0 or -1.0, 0.0 when it has. `was`: the
# side it is on its way round already, kept until it is there. A ball over the skip, or one that still comes in past the crest, is in
# the middle of its try.
func way_round(i: int, ball: Vector3, velocity: Vector3, was: float) -> float:
	var local := ball - global_position
	var r := local.dot(bearings[i])
	var off := local.dot(bearings[i].cross(Vector3.UP))
	if was != 0.0:
		return 0.0 if r >= ROUND_UNTIL or (r > CREST and absf(off) <= half_width(r)) else was
	if r >= CREST or (r > LIP and (absf(off) <= half_width(r) or -velocity.dot(bearings[i]) > COMES_IN)):
		return 0.0
	return 1.0 if off >= 0.0 else -1.0


func round_mark(i: int, side: float) -> Vector3:
	var at := bearings[i] * ROUND_AT.x + bearings[i].cross(Vector3.UP) * ROUND_AT.y * side
	return global_position + Vector3(at.x, _land_at(at) + TIP_UP, at.z)


# What the ball has just run into hard: a ramp by its number, TOWER, or NOBODY. Asked once in every step.
func read_knock(ball: Vector3, velocity: Vector3) -> int:
	var before := _knock_from
	_knock_from = velocity
	var flat := before.slide(Vector3.UP)
	if flat.length() < KNOCK or (flat - velocity.slide(Vector3.UP)).dot(flat.normalized()) < KNOCK:
		return NOBODY
	var local := ball - global_position
	for i in bearings.size():
		var r := local.dot(bearings[i])
		if r > LIP - 2.0 and r < FOOT + 2.0 and absf(local.dot(bearings[i].cross(Vector3.UP))) < half_width(r) + KNOCK_ROOM:
			return i
	return TOWER if Vector2(local.x, local.z).length() <= TOWER_REACH else NOBODY


# A ramp that was only rammed: ore jumps off its crest.
func spill(i: int) -> void:
	var side := bearings[i].cross(Vector3.UP)
	for k in SPILLS:
		var bit := make_rock(0.5 + 0.12 * (k % 3))
		bit.global_position = crest_mark(i) + side * lerpf(-HALF_WIDTH, HALF_WIDTH, (k + 0.5) / SPILLS)
		_let_fly(bit, bearings[i] * (3.0 + k % 2) + side * (k - SPILLS * 0.5) + Vector3.UP * 7.0, side * 2.0)


# A point on what lies between a skip's lip and the platform: the land, then the deck.
func _track_point(i: int, r: float, off: float) -> Vector3:
	var at := bearings[i] * r + bearings[i].cross(Vector3.UP) * off
	var out := Vector2(at.x, at.z).length()
	at.y = dished(out) if out <= DECK_RADIUS else maxf(dished(out), _land_at(at))
	return at


# The hoist's answer to a pass at skip `i`, drawn from the gantry to the platform.
func answer(i: int, what: String, reach: float) -> void:
	if _yard != null and what != Hoist.NOTHING:
		_harness.pluck(i)
	if what == Hoist.COUNTED:
		wince()
	_answer.say(i, what, reach)
	_answer.pose(_rope_ends(), _cage_eye(), Vector3.UP * Look.SHEAVE_UP, _hoist.phase < Hoist.Phase.PROP)


# Where a rope is made fast, with the skip up: the top of one post, or the middle of the bar.
func bail_top(out: Vector3, hand: float) -> Vector3:
	return out * BAIL_R + out.cross(Vector3.UP) * BAIL_OFF * hand + Vector3.UP * (dish_depth + profile(BAIL_R) + BAIL_UP - 1.0)


# Whose way the posts keep out of, also after the fight.
func follow(target: Object) -> void:
	_ball_of = target


# A post leans as far as its line at the ball's height has to go aside, and swings back once the ball is by.
func _step_posts(delta: float) -> void:
	if not is_instance_valid(_ball_of):
		return
	var ball: Vector3 = _ball_of.ball_position() - global_position
	var velocity: Vector3 = _ball_of.body().linear_velocity
	for post: Dictionary in _posts:
		var to_skip: Transform3D = (post["under"] as Node3D).transform.affine_inverse()
		var push := _post_push(post, to_skip * ball, to_skip.basis * velocity)
		if push != Vector3.ZERO:
			post["lean"] = push
			post["speed"] = Vector3.ZERO
		else:
			post["speed"] += (-post["lean"] * POST_SPRING - post["speed"] * POST_DAMP) * delta
			post["lean"] += post["speed"] * delta
		var down := (Vector3.DOWN + post["lean"] as Vector3).normalized()
		post["hinge"].basis = Basis(Quaternion(Vector3.DOWN, down))


# How far aside a post has to lean for this ball, in metres for each metre under its hinge.
func _post_push(post: Dictionary, ball: Vector3, velocity: Vector3) -> Vector3:
	var top: Vector3 = post["hinge"].position
	var under := top.y - ball.y
	if under < -1.0 or under > post["long"] + 1.0:
		return Vector3.ZERO
	var to := Vector3(top.x - ball.x, 0.0, top.z - ball.z)
	var going := Vector3(velocity.x, 0.0, velocity.z)
	var speed := going.length()
	# How far off its middle the ball would pass, and which way is out of it.
	var way := going / speed if speed > 2.0 else (to.normalized() if to.length() > 0.01 else Vector3.RIGHT)
	var ahead := to.dot(way)
	var aside := to - way * ahead
	var sees := POST_ROOM + maxf(1.0, speed * POST_SEES)
	if aside.length() >= POST_ROOM or ahead > sees or ahead < -POST_ROOM:
		post["side"] = 0.0
		return Vector3.ZERO
	var across := way.cross(Vector3.UP)
	if post["side"] == 0.0:
		post["side"] = 1.0 if aside.dot(across) >= 0.0 else -1.0
		# A post still on its way back starts from where it hangs.
		post["from"] = post["lean"]
	var share := smoothstep(0.0, 1.0, clampf((sees - ahead) / (sees - POST_ROOM), 0.0, 1.0))
	var room: float = POST_ROOM - aside.dot(across) * post["side"]
	return (post["from"] as Vector3).lerp(across * post["side"] * minf(room / maxf(under, 0.5), POST_LEANS_MOST), share)


# How far the most leaning post hangs from upright.
func posts_lean() -> float:
	return _posts.map(func(post: Dictionary) -> float: return post["lean"].length()).max()


# Metres between the middle of the ball and the line of the nearest post at its height, INF over and under them.
func post_gap(ball: Vector3) -> float:
	var gap := INF
	for post: Dictionary in _posts:
		var local: Vector3 = (post["under"] as Node3D).transform.affine_inverse() * (ball - global_position)
		var top: Vector3 = post["hinge"].position
		var under := top.y - local.y
		if under > 0.0 and under < post["long"]:
			var line: Vector3 = top + (Vector3.DOWN + post["lean"]) * under
			gap = minf(gap, Vector2(line.x - local.x, line.z - local.z).length())
	return gap


# A band painted across the lane at `r`, lying on its curve.
func _stripe(out: Vector3, r: float, wide: float, sweep: float) -> PackedVector3Array:
	return Look.stripe(half_width(r) * 0.92, r, wide, sweep, STRIPE_PARTS,
		func(along: float, off: float) -> Vector3: return _lane_point(out, along, off) + Vector3.UP * STRIPE_LIFT)


func _lane_point(out: Vector3, r: float, off: float) -> Vector3:
	return out * r + out.cross(Vector3.UP) * off + Vector3.UP * (dish_depth + lane_height(r, off))


func _build_deck() -> void:
	deck = StaticBody3D.new()
	deck.name = "Deck"
	var faces := PackedVector3Array()
	for ring in DECK_RINGS:
		for k in DECK_SIDES:
			var quad := []
			for corner in [[ring, k], [ring, k + 1], [ring + 1, k + 1], [ring + 1, k]]:
				var r: float = DECK_RADIUS * corner[0] / DECK_RINGS
				quad.append(Vector3(r, dished(r), 0.0).rotated(Vector3.UP, -TAU * corner[1] / DECK_SIDES))
			faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
	for k in DECK_SIDES:
		var rim := Vector3(DECK_RADIUS, dished(DECK_RADIUS), 0.0)
		var from := rim.rotated(Vector3.UP, -TAU * k / DECK_SIDES)
		_curtain(faces, from, rim.rotated(Vector3.UP, -TAU * (k + 1) / DECK_SIDES), Vector3(from.x, 0.0, from.z))
	deck.add_child(_collider(faces, true))
	_place(deck)
	for k in LEAVES:
		var from := TAU * k / LEAVES
		var to := TAU * (k + 1) / LEAVES
		var leaf := Look.view(Look.deck_leaf(HATCH, DECK_RADIUS, 0.4, from, to, dished), _look.deck_board())
		# Its inner edge runs under the cage's plate, so the shaft does not show round it.
		leaf.add_child(Look.view(Look.deck_bed(HATCH - 0.3, DECK_RADIUS, from, to, dished), _look.dark_iron()))
		add_child(leaf)
		_leaves.append(leaf)


func _build_cage() -> void:
	cage = Node3D.new()
	cage.name = "Cage"
	add_child(cage)
	var floor_plate := Look.view(Look.drum(HATCH - 0.2, 0.4), Look.at_lens(_look.dark_iron()), Vector3.DOWN * 0.2)
	cage.add_child(floor_plate)
	_frame = Look.view(Look.cage_frame(HATCH - 0.3, Hoist.LEVEL), Look.at_lens(_look.dark_iron()))
	cage.add_child(_frame)
	_roof = Look.view(Look.cage_roof(HATCH + 0.4), Look.at_lens(_look.worn_steel()), Vector3.UP * Hoist.LEVEL)
	cage.add_child(_roof)
	_cage_paints.assign([floor_plate.material_override, _frame.material_override])
	_log = Look.drum(PROP_RADIUS, Hoist.HUNG / LOGS - 0.3, 8)
	# The long props span the resting camera arm as they swing past the ball.
	var timber := Look.at_lens(_look.timber(), 4.75)
	for k in Hoist.PROP_CHIPS:
		var stages := range(Hoist.PROP_CHIPS).map(func(wear: int) -> Mesh: return Look.prop(PROP_RADIUS, Hoist.HUNG, wear, prop_offset(k).normalized()))
		_worn.append(stages)
		var prop := Look.view(stages[0], timber, prop_offset(k))
		cage.add_child(prop)
		props.append(prop)
	_cage_rope = Look.view(Look.drum(Look.ROPE_RADIUS * 1.6, 1.0, 8), _look.rope())
	add_child(_cage_rope)


static func prop_offset(k: int) -> Vector3:
	return Vector3(PROP_GAP, 0.0, 0.0).rotated(Vector3.UP, TAU * k / Hoist.PROP_CHIPS)


func _place(body: PhysicsBody3D) -> void:
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)


# The cage hangs outside as the first thing to strike and its Warden high in the tower, or both ride in the shaft.
func hang_out(on: bool) -> CageOut:
	if _yard != null:
		for post in _posts.filter(func(row: Dictionary) -> bool: return row["under"] == _yard):
			_posts.erase(post)
		for plate in _yard.plates:
			if is_instance_valid(plate):
				plate.queue_free()
		_yard.queue_free()
		_harness.queue_free()
		_hole_lid.queue_free()
		_yard = null
		_eye.position = Vector3.UP * EYE_UP
		for k in props.size():
			props[k].visible = true
			props[k].position.y = 0.0
		_roof.material_override = Look.at_lens(_look.worn_steel())
	_hoist.from_above = on
	if on:
		_yard = CageYard.new()
		add_child(_yard)
		_yard.build(bearings[0], _land_at, _look, cage, _roof, HATCH - 0.3)
		for hinge in _yard.posts:
			_posts.append({"under": _yard, "hinge": hinge, "long": _yard.post_long, "lean": Vector3.ZERO, "speed": Vector3.ZERO, "side": 0.0})
		_harness = Harness.new()
		add_child(_harness)
		_harness.build(_look, bearings.map(func(out: Vector3) -> Array: return [-1.0, 1.0].map(_cable_line.bind(out))))
		_hole_lid = Look.view(Look.drum(HATCH + 0.2, LID_THICK), _look.dark_iron(), Vector3.UP * (0.02 - LID_THICK * 0.5))
		add_child(_hole_lid)
	_frame.mesh = Look.cage_frame(HATCH - 0.3, Hoist.LEVEL, on)
	_ajar = 0.0
	pose()
	return _yard.out if on else null


# From the plate's iron over the slope to beyond its edge, between two of the rays.
func _cable_line(hand: float, out: Vector3) -> Array:
	return range(CABLE_STEPS + 1).map(func(k: int) -> Vector3:
		var off := lerpf(PLATE_HALF.y * PLATE_RING.y, half_width(PLATE_AT) + CABLE_OUT, float(k) / CABLE_STEPS)
		return _lane_point(out, PLATE_AT, off * hand) + Vector3.UP * PLATE_UP)


# Whether the cables run from the ramps to him: until his own rope is gone.
func harnessed() -> bool:
	return _yard != null and _harness.visible


# Both ends of the cable on one side of ramp `i`, in the world, and how far its middle is off its line now.
func cable(i: int, hand: int) -> Dictionary:
	return {"from": to_global(_cable_line(hand * 2.0 - 1.0, bearings[i])[0]), "to": to_global(rider_top()), "leap": _harness.leaps(i)}


func _is_out() -> bool:
	return _yard != null and _yard.out.stage != CageOut.Stage.HOME


# Whether the ball is in the cage that hangs outside, wherever it swings now.
func in_cage_out(ball: Vector3) -> bool:
	var local := ball - global_position - cage.position
	return _is_out() and Vector2(local.x, local.z).length() <= HATCH * _yard.wide() + TOUCH and local.y > -1.5 and local.y < Hoist.LEVEL + Look.CAGE_PITCH


# Whether the ball is neither in that cage nor in the place where it hangs at rest.
func clear_of_cage_out(ball: Vector3) -> bool:
	return not in_cage_out(ball) and to_cage_out(ball).slide(Vector3.UP).length() > HATCH * _yard.wide() + TOUCH


# Which side of the ball's way that cage hangs on: 1.0 or -1.0. Met in the middle it is always the same one.
func hand_of_cage_out(ball: Vector3, velocity: Vector3) -> float:
	var way := Vector2(velocity.x, velocity.z).normalized()
	var to := Vector2(cage.global_position.x - ball.x, cage.global_position.z - ball.z)
	return -1.0 if way.cross(to) < -MIDDLE else 1.0


# From a ball here to the place where that cage hangs at rest.
func to_cage_out(ball: Vector3) -> Vector3:
	return global_position + _yard.at_rest_place() - ball


# It is bent in where the ball met it. `sprung`: its lid flies up and every second plate comes off.
func ram_cage(velocity: Vector3, sprung: bool) -> void:
	wince()
	_yard.dent(velocity)
	if not sprung:
		return
	_ajar = ROOF_AJAR
	for plate in _yard.loose_plates():
		var away := plate.basis.z.normalized()
		plate.reparent(self)
		_let_fly(plate, velocity.slide(Vector3.UP) * 0.6 + away * 7.0 + Vector3.UP * 10.0, away.cross(Vector3.UP) * 5.0)


# Whether that cage is the thing to strike now: bright, and beating for a player who has not found it.
func call_cage(on: bool, louder := false) -> void:
	_strike_cage = on
	_louder = louder


# How far off his place he is drawn just after a ram.
func rider_shift() -> Vector3:
	if _yard == null or _hoist.phase >= Hoist.Phase.PROP:
		return Vector3.ZERO
	var aside := _yard.out.sway()
	var shift := Vector3(aside.x, _yard.out.lift() + _dip() + _strained_up(), aside.y)
	var off := (_last_ball - global_position).slide(Vector3.UP).length() if _last_ball.is_finite() else 0.0
	return shift.limit_length(lerpf(BOUND_SWING, maxf(BOUND_SWING, shift.length()), smoothstep(FREE_SWING.x, FREE_SWING.y, off)))


func rider_top() -> Vector3:
	return Vector3.UP * (_hoist.ride() - RIDER_UNDER) + rider_shift() + cast


func pose() -> void:
	var home := _answer.cage_shake() + Vector3.UP * (_hoist.ride() + _dip() + _strained_up()) + cast
	cage.transform = _yard.cage_place(home).scaled_local(Vector3(_yard.wide(), 1.0, _yard.wide())) if _is_out() else Transform3D(Basis.IDENTITY, home)
	var sheave := Vector3.UP * Look.SHEAVE_UP
	var tied := _hoist.phase < Hoist.Phase.PROP
	for i in skips.size():
		skips[i].transform = _tipped(i)
		for hand in 2:
			_ropes[i][hand].visible = tied
			var eye := _rope_eye(i, hand)
			Look.span(_ropes[i][hand], eye, sheave + bearings[i] * 2.0)
			_run_splices(i, hand, eye, sheave + bearings[i] * 2.0)
	_cage_rope.visible = tied and _yard == null
	Look.span(_cage_rope, _cage_eye(), sheave)
	_answer.pose(_rope_ends(), _cage_eye(), sheave, tied)
	if _yard == null:
		return
	_yard.pose(_cage_eye(), rider_top(), sheave, tied, Vector3.UP * _hoist.ride() + rider_shift() + cast)
	_harness.visible = tied
	if _harness.visible:
		_harness.pose(range(skips.size()).map(func(i: int) -> Array: return range(2).map(func(hand: int) -> Vector3: return _rope_eye(i, hand))), rider_top())
	_hole_lid.visible = tied
	var down := smoothstep(0.0, 1.0, _hoist.height / Hoist.LEVEL) if tied else 1.0
	_eye.position = rider_top() + Vector3.UP * lerpf(EYE_OVER_HIM, EYE_OVER_OPEN, down) + _eye.basis.z.slide(Vector3.UP) * EYE_OUT * down
	# The timbers stand in the shaft until the cage flies up on them.
	var up := clampf((_hoist.ride() - Hoist.LEVEL) / (Hoist.HUNG - Hoist.SETTLE * Hoist.PROP_CHIPS - Hoist.LEVEL), 0.0, 1.0)
	for k in props.size():
		if is_instance_valid(props[k]) and props[k].get_parent() == cage:
			props[k].visible = not tied
			props[k].position.y = -Hoist.LEVEL * (1.0 - up)
	if cast != Vector3.ZERO:
		_topple()


# He, his cage and his lamp lean over as one, round his own middle.
func _topple() -> void:
	var middle := rider_top() + Vector3.DOWN * RIDER_TALL
	for part: Node3D in [cage, _eye]:
		part.transform = Transform3D(lean, middle - lean * middle) * part.transform
	_yard.topple(lean, middle)


func _rope_eye(i: int, hand: int) -> Vector3:
	return skips[i].transform * (_gantries[i].position + bail_top(bearings[i], hand * 2.0 - 1.0))


func _rope_ends() -> Array:
	return range(skips.size()).map(func(i: int) -> Array:
		return range(2).map(func(hand: int) -> Array: return [_rope_eye(i, hand), Vector3.UP * Look.SHEAVE_UP + bearings[i] * 2.0]))


func _cage_eye() -> Vector3:
	return cage.transform * (Vector3.UP * (Hoist.LEVEL + Look.CAGE_PITCH * 0.86))


func _run_splices(i: int, hand: int, eye: Vector3, top: Vector3) -> void:
	var along := (top - eye).normalized()
	for k in SPLICES:
		var splice: Node3D = _splices[i][hand * SPLICES + k]
		splice.visible = _ropes[i][hand].visible
		var up := fposmod(k * SPLICE_GAP - _hoist.drops[i] * SPLICE_RUN, SPLICES * SPLICE_GAP)
		splice.transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), eye + along * (up + 1.0))


# A struck skip tips: its lip stays where the dish meets it and its far end goes down by the hoist's drop. A ball
# on it stands on a slope that still leads to the shaft, with no step to climb out of.
func _tipped(i: int) -> Transform3D:
	var out := bearings[i]
	var long := CREST - LIP
	var slope := (profile(CREST) - profile(LIP)) / long
	var turn := Basis(out.cross(Vector3.UP), atan(slope - _hoist.drops[i] / long) - atan(slope))
	var lip := out * LIP + Vector3.UP * (dish_depth + profile(LIP))
	return Transform3D(turn, lip - turn * lip)


# How far the tipped plate stands under its place at rest, `r` metres out.
func drop_at(i: int, r: float) -> float:
	return _hoist.drops[i] * clampf((r - LIP) / (CREST - LIP), 0.0, 1.0)


# Where to put a mark or a crew: the middle of the plate, where it is now.
func skip_mark(i: int) -> Vector3:
	var r := (LIP + CREST) * 0.5
	return global_position + bearings[i] * r + Vector3.UP * (dish_depth + profile(r) - drop_at(i, r))


# The skip a slam landing here is a blow on, or -1: the skip itself and its ramp down to the last of the rays round the strike plate.
# Lower down than its upper half a ramp counts only where the rays are painted.
func slammed_skip(at: Vector3, high := SLAM_HIGH) -> int:
	var local := at - global_position
	for i in skips.size():
		var r := local.dot(bearings[i])
		var off := absf(local.dot(bearings[i].cross(Vector3.UP)))
		if r < LIP - SLAM_PAST or off > half_width(r) + 0.5 or (r > CLIMB_FROM and not _on_plate(bearings[i], local, PLATE_RAYS.y)):
			continue
		r = maxf(r, LIP)
		var above := local.y - dish_depth - lane_height(r, off) - (-drop_at(i, r) if r < CREST else 0.0)
		if above > -2.5 and above < high:
			return i
	return -1


# What a slam that came down here drives skip `i` with. On the plate the ball's own touch has done that already. Over the
# skip and past its lip it is what the touch would have been worth. Short of it, on the ramp, it is nothing.
func slam_punch(i: int, at: Vector3) -> float:
	var out := bearings[i]
	if touches(i, at) or (at - global_position).dot(out) > CREST:
		return 0.0
	return Hoist.punch_of(Hoist.FULL_INTO, _last_velocity.dot(-out) * RAIL.x - _last_velocity.y * RAIL.y)


# Where the mark for a skip sits: on the skip's own upper edge, low enough to be part of it and not a hoop in the air,
# and still in sight of a ball at the foot of the ramp.
func crest_mark(i: int) -> Vector3:
	return global_position + bearings[i] * CREST + Vector3.UP * (dish_depth + profile(CREST) + 0.5 - drop_at(i, CREST))


# A slam that did not count: a dull puff of spoil where it landed.
func puff(at: Vector3) -> void:
	var up: float = ground.height(at.x, at.z)
	for k in 7:
		var bit := make_rock(0.45)
		bit.global_position = Vector3(at.x, up + 0.3, at.z)
		var away := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 7.0)
		_let_fly(bit, away * 5.0 + Vector3.UP * 5.0, away * 2.0)


# A slam on the heap beside the plate: the ore it hit breaks loose there and slides off down the bank.
func shed(at: Vector3) -> void:
	var local := at - global_position
	for out in bearings:
		var r := local.dot(out)
		var side := out.cross(Vector3.UP)
		var off := local.dot(side)
		if r < CREST or r > FOOT or absf(off) > half_width(r) + (CREST_UP + TROUGH) * BANK:
			continue
		var down := side * (1.0 if off >= 0.0 else -1.0)
		for k in SHEDS:
			var bit := make_rock(SHED_ROCK.x + (SHED_ROCK.y - SHED_ROCK.x) * (k % 4) / 3.0)
			bit.global_position = at + out * (k - (SHEDS - 1) * 0.5) * 1.1 + Vector3.UP * 0.6
			_let_fly(bit, down * (6.0 + k % 3 * 2.0) + out * (k - (SHEDS - 1) * 0.5) * 0.8 + Vector3.UP * (8.0 + k % 2 * 3.0), out * (3.0 if off < 0.0 else -3.0))
		return


# Where a straight run at a skip begins.
func run_up(i: int) -> Vector3:
	return global_position + bearings[i] * (FOOT + 16.0) + Vector3.UP * dish_depth


# World height of the iron over a point, or -INF where there is none.
func surface(x: float, z: float) -> float:
	var local := Vector3(x - global_position.x, 0.0, z - global_position.z)
	var best := -INF
	if deck != null and local.length() <= DECK_RADIUS:
		best = dished(local.length())
	for i in bearings.size():
		var r := local.dot(bearings[i])
		var off := absf(local.dot(bearings[i].cross(Vector3.UP)))
		if r < LIP or r > FOOT:
			continue
		var up := lane_height(r, off) - (drop_at(i, r) if r < CREST else 0.0)
		if up > land(local.length()):
			best = maxf(best, dish_depth + up)
	return global_position.y + best


# The skip the ball has just come down on, and how hard, or an empty row.
func read_blow(ball: Vector3, velocity: Vector3, delta: float) -> Dictionary:
	var before := _last_velocity
	_last_velocity = velocity
	var hit := {}
	for i in skips.size():
		if not touches(i, ball):
			_clear[i] += delta
			_armed[i] = _armed[i] or _clear[i] >= CLEAR_SECONDS
			continue
		_clear[i] = 0.0
		if not _armed[i]:
			continue
		_armed[i] = false
		var out := bearings[i]
		var into := -before.dot(normal_at((ball - global_position).dot(out), out))
		hit = {"skip": i, "into": into, "punch": Hoist.punch_of(into, before.dot(-out) * RAIL.x - before.y * RAIL.y)}
	return hit


# The skip whose gantry the ball has gone through, over or beside without touching the skip, or -1. `aimed` is the skip
# it was on its way to. Told once for each pass, PASS_WAIT after it. A ball that comes down on the skip in that time has its answer from the blow.
func read_pass(ball: Vector3, delta: float, aimed := -1) -> int:
	var before := _last_ball
	_last_ball = ball
	if _passed >= 0:
		_pass_left -= delta
		var done := _passed
		if _clear[done] < PASS_TOUCHED:
			_passed = -1
		elif _pass_left <= 0.0:
			_passed = -1
			return done
		return -1
	if not before.is_finite():
		return -1
	for i in skips.size():
		if _clear[i] >= PASS_TOUCHED and _goes_through(i, before, ball, PASS_AIMED if i == aimed else PASS_WIDE):
			_passed = i
			_pass_left = PASS_WAIT
			# Beside the posts or over the bar it cannot come down on the skip any more.
			if beside_gantry(i, ball) or ball.y > global_position.y + dish_depth + profile(BAIL_R) + BAIL_UP:
				_passed = -1
				return i
	return -1


# Whether a pass went by outside the posts.
func beside_gantry(i: int, ball: Vector3) -> bool:
	return absf((ball - global_position).dot(bearings[i].cross(Vector3.UP))) > BAIL_OFF


# Whether the ball is in among the bars of the cage, at the height the cage hangs at now.
func in_cage(ball: Vector3) -> bool:
	var local := ball - global_position
	var under := maxf(0.0, _hoist.ride() - Hoist.LEVEL) if _yard != null and _hoist.phase < Hoist.Phase.PROP else 0.0
	return not _is_out() and Vector2(local.x, local.z).length() <= HATCH + TOUCH and local.y > under - 2.0 \
		and local.y < _hoist.ride() + Hoist.LEVEL + Look.CAGE_PITCH


# The middle of the hanging cage's roof, where a mark for it stands.
func cage_top() -> Vector3:
	return global_position + (cage.position + Vector3.UP * (Hoist.LEVEL + Look.CAGE_PITCH) if _yard != null else Vector3.UP * (_hoist.ride() + Hoist.LEVEL))


# Where the sign to ram it stands: over its roof for a ball far off, and down at its bright plates for one near it, so that
# it is in the picture from everywhere.
func cage_mark(ball: Vector3) -> Vector3:
	var far := smoothstep(MARK_NEAR.x, MARK_NEAR.y, (ball - cage.global_position).slide(Vector3.UP).length())
	return cage_top().lerp(global_position + cage.position + Vector3.UP * CageYard.PLATE_UP, 1.0 - far)


# Whether the ball is over the deck, at any height.
func at_deck(ball: Vector3) -> bool:
	return Vector2(ball.x - global_position.x, ball.z - global_position.z).length() <= DECK_RADIUS


# The raised machine took no harm. `hook` also says what would take a piece of it.
func refuse(ball: Vector3, hook: bool) -> void:
	var way := Vector3(ball.x - global_position.x, 0.0, ball.z - global_position.z)
	way = way.normalized() if way.length() > 0.1 else bearings[0]
	_answer.refuse(global_position + way * HOOK_OUT + Vector3.UP * HOOK_UP if hook else Vector3.INF)


# What the answers show makes way for a lens at `eye` that looks at `ball`.
func keep_clear(eye: Vector3, ball: Vector3) -> void:
	_answer.keep_clear(eye, ball)


func cage_shake() -> Vector3:
	return _answer.cage_shake()


func hook_shown() -> bool:
	return _answer.hook_shown()


func arrow_shown(i: int) -> bool:
	return _answer.arrow_shown(i)


func _goes_through(i: int, before: Vector3, ball: Vector3, wide: float) -> bool:
	var out := bearings[i]
	var from := (before - global_position).dot(out)
	var local := ball - global_position
	var r := local.dot(out)
	if from <= BAIL_R or r > BAIL_R or from - r > PASS_JUMP or absf(local.dot(out.cross(Vector3.UP))) > wide:
		return false
	var above := local.y - dish_depth - profile(BAIL_R)
	return above > -2.0 and above < PASS_HIGH


func touches(i: int, ball: Vector3) -> bool:
	var local := ball - global_position
	var out := bearings[i]
	var r := local.dot(out)
	var off := local.dot(out.cross(Vector3.UP))
	if r < LIP or r > CREST or absf(off) > HALF_WIDTH + 0.5:
		return false
	var above: float = local.y - dish_depth - lane_height(r, off) + drop_at(i, r)
	return above * normal_at(r, out).y <= TOUCH and above > -2.0


# Whether the ball is on its way up a ramp: on the upper half of one, and going in more than across.
func climbs(ball: Vector3, velocity: Vector3) -> bool:
	var local := ball - global_position
	for out in bearings:
		var side := out.cross(Vector3.UP)
		var r := local.dot(out)
		var off := local.dot(side)
		if r < CREST or r > CLIMB_FROM or absf(off) > half_width(r):
			continue
		if local.y - dish_depth - lane_height(r, off) <= CLIMB_HIGH and -velocity.dot(out) > absf(velocity.dot(side)):
			return true
	return false


func meets_prop(ball: Vector3, delta: float) -> bool:
	var local := ball - global_position
	if Vector2(local.x, local.z).length() > PROP_REACH or local.y > _hoist.height:
		_prop_clear += delta
		return false
	var fresh := _prop_clear >= CLEAR_SECONDS
	_prop_clear = 0.0
	return fresh


# Whether the ball is where a slam would be a blow on the prop, at any height.
func by_hole(ball: Vector3) -> bool:
	return Vector2(ball.x - global_position.x, ball.z - global_position.z).length() <= PROP_SLAM


# Whether a slam landing here shakes the prop.
func slammed_prop(at: Vector3) -> bool:
	var up := at.y - global_position.y
	return by_hole(at) and up > -2.5 and up < SLAM_HIGH


# Where a blow on the prop is seen and heard: at the hole, not up at the cage.
func hole() -> Vector3:
	return global_position + Vector3.UP


# Where the sign stands on the props, at the height of the ball's own blow and clear of the planks.
# It is over those that still stand, so the last one has it to itself.
func prop_mark() -> Vector3:
	var middle := Vector3.ZERO
	var standing := 0
	for k in props.size():
		if props[k] != null and is_instance_valid(props[k]):
			middle += prop_offset(k)
			standing += 1
	return global_position + Vector3.UP * PROP_SIGN + middle / maxi(standing, 1)


# Looks at the next few ways in. True once all are known.
func look_for_ways() -> bool:
	var all := 360 / WAY_DEG
	if _ways.size() >= all:
		return true
	var space := get_world_3d().direct_space_state
	var ask := PhysicsShapeQueryParameters3D.new()
	var round_ball := SphereShape3D.new()
	round_ball.radius = TOUCH + WAY_ROOM
	ask.shape = round_ball
	ask.collision_mask = 1
	if is_instance_valid(_ball_of):
		ask.exclude = [_ball_of.body().get_rid()]
	for k in mini(WAYS_A_STEP, all - _ways.size()):
		var out := _way_of(_ways.size())
		var near := INF
		var r := WAY_FROM
		while r > WAY_TO:
			var at := global_position + out * r
			at.y = maxf(ground.height(at.x, at.z), surface(at.x, at.z)) + round_ball.radius + 0.3
			ask.transform.origin = at
			if not space.intersect_shape(ask, 1).is_empty():
				near = r
			r -= WAY_STEP
		_ways.append(near)
	return false


func _way_of(k: int) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, deg_to_rad(k * WAY_DEG))


func _way_at(ball: Vector3) -> int:
	return posmod(roundi(rad_to_deg(atan2(ball.x - global_position.x, ball.z - global_position.z)) / WAY_DEG), 360 / WAY_DEG)


# Whether a ball here can go straight at the props.
func way_is_free(ball: Vector3) -> bool:
	return _ways.size() < 360 / WAY_DEG or _flat_gap(ball) < _ways[_way_at(ball)]


# The next free way from here, to the side it is led to already or to the nearer one: {"side", "at"}, empty when it stands in one.
func way_to_props(ball: Vector3, was := 0.0) -> Dictionary:
	if way_is_free(ball):
		return {}
	var all := _ways.size()
	var here := _way_at(ball)
	for k in range(1, all / 2):
		for side: float in [1.0, -1.0] if was == 0.0 else [was]:
			if _ways[posmod(here + int(side) * k, all)] < INF:
				continue
			var deep := 0
			while deep < WAY_IN * 2 and _ways[posmod(here + int(side) * (k + deep + 1), all)] == INF:
				deep += 1
			var out := _way_of(posmod(here + int(side) * (k + deep / 2), all)) * clampf(_flat_gap(ball), WAY_AT.x, WAY_AT.y)
			return {"side": side, "at": global_position + Vector3(out.x, _land_at(out) + TIP_UP, out.z)}
	return {}


# The props are the thing to strike now, in the colour of it.
func call_props(now := true) -> void:
	var paint := Look.at_lens(_look.to_strike() if now else _look.timber(), 4.75)
	for prop in props:
		if is_instance_valid(prop):
			prop.material_override = paint


func props_bright() -> bool:
	return props.all(func(prop) -> bool: return not is_instance_valid(prop) or prop.material_override.resource_name == "pit_hoist_to_strike")


# How many timbers still hold the cage.
func timbers_left() -> int:
	return props.filter(func(prop): return is_instance_valid(prop)).size()


func show_event(event: Dictionary) -> void:
	match event["kind"]:
		Hoist.ARRIVED:
			_answer.arrive()
			caught()
		Hoist.KEPT:
			# The cage stops hard where it hangs now.
			_answer.refuse(Vector3.INF)
			caught()
			wince()
		Hoist.SANK, Hoist.SNAPPED:
			_answer.sink()
		Hoist.HANGS:
			call_props()
		Hoist.CHIPPED:
			_answer.refuse(Vector3.INF)
			wince()
			_wear_props(Hoist.PROP_CHIPS - int(event["left"]))
		Hoist.PROP_OUT:
			call_props(false)
			for k in props.size():
				_throw_prop(k)


# Each blow takes one timber out from under the cage, so those that still stand are the blows it still needs. They are
# worn, the planks round the hole jump and splinters fly.
func _wear_props(blows: int) -> void:
	_jolted = 0.0
	while timbers_left() > Hoist.PROP_CHIPS - blows:
		_throw_prop(_met_prop())
	for k in props.size():
		if is_instance_valid(props[k]):
			props[k].mesh = _worn[k][mini(blows, _worn[k].size() - 1)]
	for k in SPLINTERS:
		var away := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / SPLINTERS)
		var bit := Look.view(Look.box(Vector3(0.14, 1.3, 0.14)), _look.timber(), away * PROP_REACH + Vector3.UP * (2.0 + k % 3))
		add_child(bit)
		_let_fly(bit, _last_velocity * 0.4 + away * 6.0 + Vector3.UP * 7.0, away.cross(Vector3.UP) * 6.0)


# Of the timbers that stand, the one the ball has met.
func _met_prop() -> int:
	var met := -1
	for k in props.size():
		if props[k] != null and is_instance_valid(props[k]) and (met < 0 or _off_prop(k) < _off_prop(met)):
			met = k
	return met


func _off_prop(k: int) -> float:
	return (_last_ball - global_position - prop_offset(k)).slide(Vector3.UP).length() if _last_ball.is_finite() else float(k)


func _throw_prop(k: int) -> void:
	var prop := props[k]
	if prop == null or not is_instance_valid(prop):
		return
	props[k] = null
	var away := _aside(prop, k)
	for j in LOGS:
		var bit := Look.view(_log, prop.material_override)
		add_child(bit)
		bit.global_transform = prop.global_transform * Transform3D(Basis.IDENTITY, Vector3.DOWN * Hoist.HUNG * (j + 0.5) / LOGS)
		_let_fly(bit, _last_velocity * 0.6 + away * (13.0 + 2.0 * (j % 2)) + Vector3.UP * (9.0 - j), away.cross(Vector3.UP) * -(4.0 + j))
	prop.queue_free()


# Off to the nearer side of the picture and a little into it, so that nothing thrown crosses the middle of it.
func _aside(node: Node3D, k: int) -> Vector3:
	var lens := get_viewport().get_camera_3d()
	if lens == null:
		return prop_offset(k).normalized()
	var right := lens.global_basis.x.slide(Vector3.UP).normalized()
	var off := (node.global_position - lens.global_position).dot(right)
	var side := signf(off) if absf(off) > 0.5 else (1.0 if k % 2 == 0 else -1.0)
	return (right * side + Vector3.UP.cross(right) * 0.35).normalized()


func break_deck() -> void:
	if deck == null:
		return
	deck.queue_free()
	deck = null
	for leaf in _leaves:
		_let_fly(leaf, Vector3.DOWN * 14.0, Vector3.RIGHT.rotated(Vector3.UP, _pieces.size()) * 1.4)
	_leaves.clear()


func hive() -> MeshInstance3D:
	return _yard.hive() if _yard != null else null


# How far this place is from what is drawn of him and his cage while they are thrown out: his bars, and the cage on them.
func fallen_gap(at: Vector3) -> float:
	var middle := rider_top() + Vector3.DOWN * RIDER_TALL
	var local := lean.inverse() * (at - global_position - middle) + middle - Vector3.UP * _hoist.ride() - cast
	var out := Vector2(local.x, local.z).length()
	var gap := INF
	for part: Vector3 in FALLEN:
		gap = minf(gap, Vector2(maxf(0.0, out - part.z), maxf(0.0, maxf(part.x - local.y, local.y - part.y))).length())
	return gap


# His cage breaks up where he lies: the parts fly on with the ball and off to both sides of its way, so that none comes
# between it and the eye, and nothing of it stays.
func break_cage(run: Vector3) -> void:
	if not cage.visible:
		return
	var parts: Array = [_frame, _roof] + _yard.break_up()
	for k in parts.size():
		if not is_instance_valid(parts[k]) or not parts[k].is_visible_in_tree():
			continue
		var away := _aside(parts[k], k)
		parts[k].reparent(self)
		_let_fly(parts[k], run.slide(Vector3.UP) + away * (15.0 + k % 4 * 3.0) + Vector3.UP * (9.0 + k % 3 * 3.0), away.cross(Vector3.UP) * -(3.0 + k % 3))
	cage.visible = false
	_eye.visible = false
	_since_broken = 0.0


# He is on his way down, or the moment of his breaking still lasts: no box comes up on the screen.
func falling() -> bool:
	return cast != Vector3.ZERO and _since_broken < BREAK_HELD


func make_rock(radius: float) -> Node3D:
	_shards += 1
	var rock := _look.loose_stone(radius, _shards)
	rock.rotation = Vector3(_shards * 1.7, _shards * 2.3, _shards * 0.9)
	add_child(rock)
	return rock


# A falling load of ore: separate broken pieces with sky between them, never one smooth lump.
func make_load() -> Node3D:
	var pile := Node3D.new()
	add_child(pile)
	for piece: Array in LOAD:
		var rock := make_rock(piece[1])
		rock.reparent(pile, false)
		rock.position = piece[0]
	return pile


func shatter_rock(rock: Node3D) -> void:
	if not is_instance_valid(rock):
		return
	rock.visible = false
	for k in 6:
		var bit := make_rock(0.7)
		bit.global_position = rock.global_position
		var away := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 6.0)
		_let_fly(bit, away * 7.0 + Vector3.UP * 8.0, away * 3.0)


func loose_pieces() -> Array:
	return _pieces.map(func(piece: Dictionary): return piece["node"]).filter(func(node) -> bool: return is_instance_valid(node))


# How many loose pieces are in the air or on their way down now.
func pieces_flying() -> int:
	return _pieces.size()


func _let_fly(node: Node3D, velocity: Vector3, spin: Vector3) -> void:
	LoosePaint.wear(node)
	_pieces.append({"node": node, "velocity": velocity, "spin": spin, "left": PIECE_SECONDS})


# Called when the Warden goes and the shaft is open: the iron covers it no longer and stays until the stage goes.
func outlive(warden: Node3D) -> void:
	_beaten = true
	if warden.fleet != null:
		var events: Object = warden.fleet.events()
		SignalLifetime.listen(self, events.stage_content_cleared, func(_reason = ""): queue_free())
		SignalLifetime.listen(self, events.stage_entered, func(_stage = 0, _retry = false): queue_free())


# The deck a beaten Warden left whole falls in once the ball and its picture are well off it, and the shaft is open.
func _open_shaft() -> void:
	var lens := get_viewport().get_camera_3d()
	var near: Array[Vector3] = []
	if lens != null:
		near.append(lens.global_position)
	if is_instance_valid(_ball_of):
		near.append(_ball_of.ball_position())
	for at in near:
		if deck != null and _flat_gap(at) < DECK_RADIUS + OFF_DECK:
			return
	break_deck()
	remove_from_group(COVERS)
	_beaten = false


func _flat_gap(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()


# A point on or right beside a ramp or its skip, moved off it to the nearer side by `room` more. One at the wide mouth
# also goes on to where the ramp is narrow, so that a ball coming up still has it in the picture. Any other point as it is.
func beside_ramps(at: Vector3, room: float) -> Vector3:
	var local := at - global_position
	for out in bearings:
		var r := local.dot(out)
		var side := out.cross(Vector3.UP)
		var off := local.dot(side)
		var clear := half_width(r) + room
		if r > LIP - room and r < FOOT + room and absf(off) < clear:
			var narrow := minf(r, FLARE_FROM)
			clear = half_width(narrow) + room
			return at + side * ((clear if off >= 0.0 else -clear) - off) + out * (narrow - r)
	return at


# The planks round the hole jump one after the other. What the ball rolls on does not move.
func _jolt(delta: float) -> void:
	if _jolted >= JOLT_SECONDS:
		return
	_jolted += delta
	var share := maxf(0.0, 1.0 - _jolted / JOLT_SECONDS)
	for k in _leaves.size():
		_leaves[k].position.y = JOLT * share * absf(sin(_jolted * 22.0 + k * 0.8)) if share > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	_answer.step(delta)
	if _beaten:
		_open_shaft()
	var lens := get_viewport().get_camera_3d()
	if lens != null and cage.visible:
		clear_lens(lens.global_position)
	if lens != null and _last_ball.is_finite():
		keep_clear(lens.global_position, _last_ball)
	_jolt(delta)
	_step_posts(delta)
	_step_strikes(delta)
	_step_eye(delta)
	_since_caught += delta
	if _since_broken >= 0.0:
		_since_broken += delta
	_step_cage_out(delta)
	for piece: Dictionary in _pieces.duplicate():
		piece["left"] -= delta
		if piece["left"] <= 0.0 or not is_instance_valid(piece["node"]):
			if is_instance_valid(piece["node"]):
				piece["node"].queue_free()
			_pieces.erase(piece)
			continue
		piece["velocity"] += Vector3.DOWN * PIECE_FALL * delta
		piece["node"].global_position += piece["velocity"] * delta
		if piece["spin"].length_squared() > 0.0:
			piece["node"].global_rotate(piece["spin"].normalized(), piece["spin"].length() * delta)


func _plate(body: PhysicsBody3D, out: Vector3, from: float, to: float, mat: Material, sides: Material = null) -> void:
	var rows: Array = []
	for k in STEPS + 1:
		var r := lerpf(from, to, float(k) / STEPS)
		var half := half_width(r)
		var offs: Array = range(ACROSS + 1).map(func(j: int) -> float: return lerpf(-half, half, float(j) / ACROSS))
		offs.push_front(-half - _fall(out, r, -1.0) * BANK)
		offs.push_back(half + _fall(out, r, 1.0) * BANK)
		rows.append(offs.map(func(off: float) -> Vector3: return _lane_point(out, r, off)))
	var lane := PackedVector3Array()
	var banks := PackedVector3Array()
	var ends := PackedVector3Array()
	var last: int = rows[0].size() - 2
	for k in STEPS:
		for j in last + 1:
			var quad := [rows[k][j], rows[k + 1][j], rows[k][j + 1], rows[k + 1][j], rows[k + 1][j + 1], rows[k][j + 1]]
			if j == 0 or j == last:
				banks.append_array(quad)
			else:
				lane.append_array(quad)
	for k in [0, STEPS]:
		for j in last + 1:
			_curtain(ends, rows[k][j], rows[k][j + 1], -out if k == 0 else out)
	# Held from outside only: with the iron filled, a ball that got in must be let out, not kept.
	body.add_child(_collider(lane + banks + ends, false))
	_fill(body, out, SKIP_FILL if from < CREST else RAMP_FILL)
	if sides == null:
		body.add_child(Look.view(Look.skin(lane + banks + ends), mat))
		return
	body.add_child(Look.view(Look.painted_floor(lane, out), mat))
	body.add_child(Look.view(Look.skip_end(ends, out.cross(Vector3.UP)), sides))
	for pair: Array in [[1, 0], [last, last + 1]]:
		var side := pair.map(func(j: int) -> Array: return rows.map(func(row: Array) -> Vector3: return row[j]))
		body.add_child(Look.view(Look.skip_side(side[0], side[1]), sides))


# No ball is ever under the iron: there is no room there, and a ball that a rising skip meets is pushed up its bank.
# Each length is a bank on either side and a core between them, so every piece is convex and its nearest way out is the skin.
func _fill(body: PhysicsBody3D, out: Vector3, lengths: Array) -> void:
	for length: Array in lengths:
		var corners := [[], [], []]
		for r: float in length:
			var half := half_width(r)
			var core := half * 0.5
			corners[0].append_array([_lane_point(out, r, -half - _fall(out, r, -1.0) * BANK), _lane_point(out, r, -half), _lane_point(out, r, -core)])
			corners[1].append_array([-core, core].map(func(off: float) -> Vector3: return _lane_point(out, r, 0.0) + out.cross(Vector3.UP) * off))
			corners[2].append_array([_lane_point(out, r, core), _lane_point(out, r, half), _lane_point(out, r, half + _fall(out, r, 1.0) * BANK)])
		for tops: Array in corners:
			var points := PackedVector3Array()
			for top: Vector3 in tops:
				points.append(top + Vector3.DOWN * FILL_UNDER)
				points.append(Vector3(top.x, dish_depth - FILL_DEEP, top.z))
			var solid := ConvexPolygonShape3D.new()
			solid.points = points
			var shape := CollisionShape3D.new()
			shape.shape = solid
			body.add_child(shape)


# How far down the side of the iron has to reach from the lane's edge to go BURIED into the ground there. It is
# measured from the land itself, so a wrong dish can cost height and never opens a gap a ball could roll into.
func _fall(out: Vector3, r: float, hand: float) -> float:
	var half := half_width(r)
	var edge := dish_depth + lane_height(r, half)
	var fall := BURIED
	for pass_ in 4:
		fall = maxf(0.0, edge - _land_at(_lane_point(out, r, hand * (half + fall * BANK)))) + BURIED
	return fall


# A wall from the edge `a`-`b` down into the ground under it, facing `outward`.
func _curtain(faces: PackedVector3Array, a: Vector3, b: Vector3, outward: Vector3) -> void:
	var quad := [a, b, Vector3(b.x, minf(b.y, _land_at(b) - BURIED), b.z), Vector3(a.x, minf(a.y, _land_at(a) - BURIED), a.z)]
	# Godot shows the face whose corners run clockwise to the eye.
	if (quad[1] - quad[0]).cross(quad[2] - quad[0]).dot(outward) > 0.0:
		quad = [quad[1], quad[0], quad[3], quad[2]]
	faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])


# The roads and the loose rock round the ramps. A ball that starts near them, as Continue can set it, has them at once,
# while the launch picture still covers the park. From far away they come over the next pictures.
func lay_roads(ball: Vector3) -> void:
	var near := ball.distance_to(global_position) < ROADS_AT_ONCE
	for part in await Spill.lay(bearings, _heap_edge, _on_ground, _look, Signal() if near else get_tree().process_frame):
		add_child(part)


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, ground.height(global_position.x + at.x, global_position.z + at.z) - global_position.y, at.z)


# Where the heap of a ramp meets the ground: up one bank, round the foot and back down the other, each point with the
# way that leads off the heap.
func _heap_edge(out: Vector3, parts: int) -> Array:
	var side := out.cross(Vector3.UP)
	var rim := []
	for hand in [-1.0, 1.0]:
		var bank := range(parts + 1).map(func(k: int) -> Array:
			var r := lerpf(CREST, FOOT, float(k) / parts)
			var off: float = half_width(r) + maxf(0.0, _fall(out, r, hand)) * BANK
			return [out * r + side * hand * off, side * hand])
		if hand > 0.0:
			bank.reverse()
			for k in range(1, parts):
				var a := PI * k / parts
				rim.append([out * FOOT - side * cos(a) * MOUTH, (out * sin(a) - side * cos(a)).normalized()])
		rim.append_array(bank)
	return rim


# The land under a point of the rig, in the rig's own height.
func _land_at(at: Vector3) -> float:
	return ground.terrain.height(global_position.x + at.x, global_position.z + at.z) - global_position.y


func _collider(faces: PackedVector3Array, both_sides: bool) -> CollisionShape3D:
	var skin := ConcavePolygonShape3D.new()
	skin.backface_collision = both_sides
	skin.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = skin
	return shape
