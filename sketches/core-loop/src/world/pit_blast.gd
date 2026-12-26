extends Node3D
## A rock face the player blasts: a crank, a siren, rows of shots, and the block comes down as a slope.
##
## The slope is part of the baked ground from the start (the park rows `blast_fill` and `blast_slope`),
## hidden inside the block, so no solid ever rises. The block's top is a row of strips across the slope.
## The front one drops first, and each tilts down and away from a ball riding on it until it has sunk
## through the slope, which then carries the ball. Nothing here writes the ball's velocity. Every pose is
## a function of the time since the siren was last wound up, so a blast is the same at any physics rate.

const Augments := preload("res://src/movement/augments.gd")
const BlastDust := preload("res://src/world/blast_dust.gd")
const BlastFlight := preload("res://src/world/blast_flight.gd")
const BlastLamps := preload("res://src/world/blast_lamps.gd")
const BlastRock := preload("res://src/world/blast_rock.gd")
const BlastSiren := preload("res://src/world/blast_siren.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const BALL_R := 1.0
const PLATE_M := 2.0
const EASE_M := 0.9
const EASE_DOWN_M := 0.05
## The cover over the whole block: how high it lies, how far it runs out level, where it goes under the ground, how deep, and how
## far forward the ground beside the block is level.
const COVER_UP_M := 0.03
const COVER_LEVEL_M := 1.0
const COVER_OUT_M := 5.6
const COVER_DOWN_M := 0.05
const COVER_SIDE_M := 31.0
## How the top comes down: how many strips, how long one falls, how much later the one behind it goes.
const STRIPS := 5
const FALL_S := 1.5
const STRIP_GAP_S := 0.25
const WALL_M := 3.0
const SHOTS := 6
const SHOT_GAP_S := 0.25
## The rock starts to move while the last rows are still going.
const SLIDE_AT_S := 1.0
## Every strip ends at least this far under the ground it covered, so the ground takes over everywhere.
const SINK_M := 0.3
## Loose rock runs on over the bench in front: how far, how long, and how hard it shoves.
const RUN_M := 24.0
const RUN_S := 1.9
const RUN_WAVE_M := 5.0
const RUN_HARM := 12.0
const RUN_PUSH := 55.0
const CRUSH_HARM := 240.0
## The red lane on the ground in front stands this long before the first shot, so 2.5 s before the rock moves.
const MARK_S := 1.5
## The red stays this near the floor, off the face and the boulders that fall through it.
const MARK_UP_M := 0.6
## The picture runs on this long after the first shot: the dust thins out and the boulders sink in.
const PICTURE_S := 6.0
const CRANK_MID := Vector3(0.0, 1.0, 0.0)
## How near the ball's middle has to pass to turn the crank, and how far off it has to go before it can again.
const CRANK_REACH_M := 1.9
const CRANK_CLEAR_M := 3.5
const CRANK_MPS := 3.0
## A ball that moves further than this in one tick was placed there and did not roll past.
const CRANK_JUMP_M := 20.0
const CRANK_BITE_M := 1.2
## How many times a running siren can be wound back to its full length.
const WINDS := 2
## Rows of lamps on stakes along the block's front edge, the lowest and foremost first.
const LAMP_ROWS := 3
const LAMP_GAP_M := 6.0
const LAMP_BACK_M := Vector2(1.0, 0.75)
const LAMP_UP_M := Vector2(1.2, 1.2)

enum Phase { WHOLE, SIREN, FIRING, SLIDING, DOWN }

## What the sound and picture hang on: "crank", "siren", "wound" (the siren starts over), "shot" (once
## per row), "slide", "rest".
signal moment(blast_id: String, what: String, at: Vector3)

class Strip extends RefCounted:
	var body: AnimatableBody3D
	var z := 0.0
	var deep := 0.0
	var wait_s := 0.0
	var drop := 0.0
	var tilt := 0.0
	var u := 0.0

	# How far the top has come down, `ahead` metres in front of the strip's back edge.
	func down(ahead: float) -> float:
		return drop * u + ahead * tan(tilt * u)


# The hook bites the crank. The ball never touches this body.
class CrankBite extends StaticBody3D:
	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position


class Face extends RefCounted:
	var id := ""
	var origin := Vector3.ZERO
	var basis := Basis.IDENTITY
	var size := Vector3.ZERO
	var siren_s := 9.0
	var ground := ""
	var phase := Phase.WHOLE
	var lidded := false
	var t := 0.0
	var shots := 0
	var post := Vector3.ZERO
	var bite: CrankBite
	var touching := false
	var wound := 0
	var lamp_rows: Array[Node3D] = []
	var strips: Array[Strip] = []
	var walls: Array[StaticBody3D] = []
	var rock: BlastRock
	var dust: BlastDust
	var siren: BlastSiren
	var mark: Telegraph
	var flight := BlastFlight.new()
	var picture_s := 0.0
	var struck := {}
	var ball_struck := false
	## The ball was on top while the rock moved, so the rock in front is its own ride and not a danger.
	var ball_rides := false

	func place() -> Transform3D:
		return Transform3D(basis, origin)

	func world(local: Vector3) -> Vector3:
		return origin + basis * local

	func local(point: Vector3) -> Vector3:
		return basis.inverse() * (point - origin)

	func fired_s() -> float:
		return t - siren_s

	func down(z: float) -> float:
		var strip := strips[clampi(int(z / size.x * strips.size()), 0, strips.size() - 1)]
		return strip.down(z - strip.z)


var _ctx := {}
var _faces: Array[Face] = []
var _done := {}
var _ball_was := Vector3.INF


## ctx: height, lid, player and, when present, terrain (the ground the danger lane is laid on), events (the
## hook turns the crank), hurt, seed and draw.
## `done` keeps the ids of the faces already down in this stage and is written to.
func build(blast_rows: Array, ctx: Dictionary, done: Dictionary) -> void:
	teardown()
	_ctx = ctx
	_done = done
	if _ctx.get("events") != null:
		_ctx.events.harpoon_bit.connect(_on_hook)
	for row: Dictionary in blast_rows:
		var f := _make(row)
		_faces.append(f)
		if _done.has(f.id):
			_finish(f)
		else:
			_lay_mark(f)


func teardown() -> void:
	if _ctx.get("events") != null and _ctx.events.harpoon_bit.is_connected(_on_hook):
		_ctx.events.harpoon_bit.disconnect(_on_hook)
	_ball_was = Vector3.INF
	for f in _faces:
		_lid(f, false)
	_faces.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


func step(delta: float) -> void:
	var ball := _ball()
	for f in _faces:
		_touch_crank(f, ball)
	_ball_was = ball
	for f in _faces:
		if f.phase != Phase.WHOLE and f.phase != Phase.DOWN:
			f.t += delta
			_advance(f, delta)
		_picture(f, delta, ball)


## Turns the crank. False when this face is already going or gone.
func crank(id: String) -> bool:
	var f := _face(id)
	if f == null or f.phase != Phase.WHOLE:
		return false
	f.phase = Phase.SIREN
	f.t = 0.0
	_light_lamps(f)
	moment.emit(id, "crank", f.post)
	moment.emit(id, "siren", f.post)
	return true


## Winds a running siren back to its full length. False before the crank is turned, from the first shot on,
## and once it has been wound WINDS times.
func wind(id: String) -> bool:
	var f := _face(id)
	if f == null or f.phase != Phase.SIREN or f.wound >= WINDS:
		return false
	f.wound += 1
	f.t = 0.0
	if f.mark != null:
		f.mark.stand_by()
	_light_lamps(f)
	moment.emit(id, "wound", f.post)
	return true


## How often the siren has been wound back.
func winds_of(id: String) -> int:
	var f := _face(id)
	return f.wound if f != null else 0


## How many lamp rows are lit: one for the first hit on the crank and one more for each wind.
func lamps_lit(id: String) -> int:
	var f := _face(id)
	return 1 + f.wound if f != null and f.phase != Phase.WHOLE and f.phase != Phase.DOWN else 0


## The node of lamp row `k`, which rides down with the block's front edge. Its "places" are the bulbs,
## local to it. It is empty when nothing is drawn.
func lamp_row(id: String, k: int) -> Node3D:
	return _face(id).lamp_rows[k]


## The foot of the crank.
func post_of(id: String) -> Vector3:
	return _face(id).post


func phase_of(id: String) -> int:
	var f := _face(id)
	return f.phase if f != null else -1


## Seconds until the first shot, below zero once it has gone. INF while nobody has turned the crank.
func fuse_left(id: String) -> float:
	var f := _face(id)
	return f.siren_s - f.t if f != null and f.phase != Phase.WHOLE else INF


## True once the loose rock has caught the ball.
func caught_ball(id: String) -> bool:
	var f := _face(id)
	return f != null and f.ball_struck


## True while `point` is inside the block or the rock coming down: under its top and over the ground.
func in_rock(id: String, point: Vector3) -> bool:
	var f := _face(id)
	var p := f.local(point)
	return f.phase != Phase.DOWN and absf(p.x) < f.size.z * 0.5 and p.z > 0.0 and p.z < f.size.x \
			and p.y < -f.down(p.z) and p.y > -_ground_down(f, p.z)


## Where `point` is on the block: x across, y above its top, z forward from the back edge.
func local_of(id: String, point: Vector3) -> Vector3:
	return _face(id).local(point)


func world_of(id: String, local: Vector3) -> Vector3:
	return _face(id).world(local)


## Where the loose stones come to rest. Empty when nothing is drawn.
func stones_of(id: String) -> PackedVector3Array:
	var f := _face(id)
	return f.rock.ends() if f.rock != null else PackedVector3Array()


## How long after the first shot the last dust is gone. 0 when nothing is drawn.
func dust_ends_s(id: String) -> float:
	var f := _face(id)
	return f.dust.ends_at() if f.dust != null else 0.0


func _face(id: String) -> Face:
	for f in _faces:
		if f.id == id:
			return f
	return null


# --- the whole block ---

func _make(row: Dictionary) -> Face:
	var f := Face.new()
	f.id = String(row.id)
	f.size = Vector3(row.size[0], row.size[1], row.size[2])
	f.siren_s = float(row.siren_s)
	f.ground = row.ground
	f.basis = Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	var back := Vector3(row.at[0], 0.0, row.at[1])
	f.origin = back + Vector3.UP * _height(back - f.basis.z * 3.0)
	_make_strips(f)
	# The walls stop short of the top: the strips lie over them.
	var tall := f.size.y - PLATE_M * 0.5
	var mid := -PLATE_M * 0.5 - tall * 0.5
	_wall(f, Vector3(0.0, mid, f.size.x - WALL_M * 0.5), Vector3(f.size.z, tall, WALL_M))
	for side in [-1.0, 1.0]:
		_wall(f, Vector3(side * (f.size.z - WALL_M) * 0.5, mid, f.size.x * 0.5), Vector3(WALL_M, tall, f.size.x))
	_cover(f)
	_lid(f, true)
	var post := Vector3(row.post[0], 0.0, row.post[1])
	f.post = post + Vector3.UP * _height(post)
	_place_lamps(f)
	if bool(_ctx.get("draw", true)):
		_draw(f)
	if not _done.has(f.id):
		_make_bite(f)
	return f


func _make_strips(f: Face) -> void:
	var deep := f.size.x / STRIPS
	for k in STRIPS:
		var strip := Strip.new()
		strip.z = k * deep
		strip.deep = deep
		strip.wait_s = (STRIPS - 1 - k) * STRIP_GAP_S
		var from := _ground_down(f, strip.z)
		strip.tilt = atan2(_ground_down(f, strip.z + deep) - from, deep)
		strip.drop = from + SINK_M
		for i in 13:
			var ahead := deep * i / 12.0
			strip.drop = maxf(strip.drop, _ground_down(f, strip.z + ahead) - ahead * tan(strip.tilt) + SINK_M)
		strip.body = AnimatableBody3D.new()
		strip.body.name = "Blast_%s_top%d" % [f.id, k]
		strip.body.sync_to_physics = false
		strip.body.collision_mask = 0
		strip.body.add_child(_plate(Vector3(f.size.z, PLATE_M, deep)))
		add_child(strip.body)
		strip.body.transform = Transform3D(f.basis, f.world(Vector3(0.0, 0.0, strip.z)))
		f.strips.append(strip)


func _place_lamps(f: Face) -> void:
	var front: Strip = f.strips[-1]
	var many := int((f.size.z - 2.0) / LAMP_GAP_M) + 1
	for k in LAMP_ROWS:
		var row := Node3D.new()
		row.name = "BlastLamps_%s_%d" % [f.id, k]
		var places := PackedVector3Array()
		for i in many:
			places.append(Vector3((i - (many - 1) * 0.5) * LAMP_GAP_M, 0.0, 0.0))
		row.set_meta("places", places)
		front.body.add_child(row)
		if bool(_ctx.get("draw", true)):
			BlastLamps.dress(row, places, LAMP_UP_M.x + LAMP_UP_M.y * k)
		row.position = Vector3(0.0, LAMP_UP_M.x + LAMP_UP_M.y * k, front.deep - LAMP_BACK_M.x - LAMP_BACK_M.y * k)
		f.lamp_rows.append(row)


func _light_lamps(f: Face) -> void:
	for k in LAMP_ROWS:
		BlastLamps.light(f.lamp_rows[k], k < lamps_lit(f.id))


func _make_bite(f: Face) -> void:
	f.bite = CrankBite.new()
	f.bite.name = "Blast_%s_crank" % f.id
	f.bite.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	f.bite.collision_mask = 0
	f.bite.add_to_group(Augments.ANCHOR_GROUP)
	f.bite.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	var ball := SphereShape3D.new()
	ball.radius = CRANK_BITE_M
	var holder := CollisionShape3D.new()
	holder.shape = ball
	f.bite.add_child(holder)
	add_child(f.bite)
	f.bite.position = f.post + CRANK_MID


# How far the baked slope lies under the block's top.
func _ground_down(f: Face, z: float) -> float:
	return f.origin.y - _bare_height(f.world(Vector3(0.0, 0.0, clampf(z, 0.0, f.size.x))), f)


static func _slide_s() -> float:
	return maxf(RUN_S, (STRIPS - 1) * STRIP_GAP_S + FALL_S)


func _wall(f: Face, centre: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Blast_%s_wall%d" % [f.id, f.walls.size()]
	body.collision_mask = 0
	body.add_child(_shape(size, Vector3.ZERO))
	add_child(body)
	body.transform = Transform3D(f.basis, f.world(centre))
	f.walls.append(body)


# One solid without a seam lies over the strips until they fall. It also bridges the trench beside the block, and sinks into the
# level ground at one degree. Without it a ball of 60 m/s is thrown up at 4 m/s at the back and at 17 m/s at the trench.
func _cover(f: Face) -> void:
	var half := f.size.z * 0.5
	var xs: Array[float] = [-half - COVER_OUT_M, -half - COVER_LEVEL_M, -half, half, half + COVER_LEVEL_M, half + COVER_OUT_M]
	var zs: Array[float] = [-COVER_OUT_M, -COVER_LEVEL_M, minf(COVER_SIDE_M, f.size.x), f.size.x]
	var at := func(i: int, k: int) -> Vector3:
		var rim := i == 0 or i == xs.size() - 1 or k == 0
		return Vector3(xs[i], -COVER_DOWN_M if rim else COVER_UP_M, zs[k])
	var faces := PackedVector3Array()
	for k in zs.size() - 1:
		for i in xs.size() - 1:
			if k == zs.size() - 2 and i != 2:
				continue
			var a: Vector3 = at.call(i, k)
			var b: Vector3 = at.call(i + 1, k)
			var c: Vector3 = at.call(i, k + 1)
			var d: Vector3 = at.call(i + 1, k + 1)
			faces.append_array([a, b, d, a, d, c])
	var skin := ConcavePolygonShape3D.new()
	skin.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = skin
	var body := StaticBody3D.new()
	body.name = "Blast_%s_cover" % f.id
	body.collision_mask = 0
	body.add_child(holder)
	add_child(body)
	body.transform = f.place()
	# It goes when the walls go.
	f.walls.append(body)


# A strip's solid, from its back edge forward. All round, its top runs down a little: over a square edge of 2 cm, and even over
# the seam between two level boxes, a ball of 26 m/s is thrown up at 5 to 7 m/s.
static func _plate(size: Vector3) -> CollisionShape3D:
	var points := PackedVector3Array()
	for x: float in [-0.5, 0.5]:
		for z: float in [0.0, 1.0]:
			var corner := Vector3(size.x * x, 0.0, size.z * z)
			var inward := Vector3(-signf(x), 0.0, 1.0 - 2.0 * z) * EASE_M
			points.append_array([corner + inward, corner + Vector3.DOWN * EASE_DOWN_M, corner + Vector3.DOWN * size.y])
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var holder := CollisionShape3D.new()
	holder.shape = hull
	return holder


static func _shape(size: Vector3, at: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var holder := CollisionShape3D.new()
	holder.shape = box
	holder.position = at
	return holder


# --- the crank ---

# The ball rolls through the crank and turns it: nothing solid stands there, so it costs no speed.
func _touch_crank(f: Face, ball: Vector3) -> void:
	var crank_at := f.post + CRANK_MID
	if f.touching:
		f.touching = ball.distance_to(crank_at) < CRANK_CLEAR_M
		return
	var from := _ball_was if _ball_was.is_finite() and _ball_was.distance_to(ball) < CRANK_JUMP_M else ball
	var nearest := Geometry3D.get_closest_point_to_segment(crank_at, from, ball)
	if nearest.distance_to(crank_at) > CRANK_REACH_M or _ctx.player.state.velocity.length() < CRANK_MPS:
		return
	f.touching = true
	_hit_crank(f)


func _on_hook(body: Node3D, _at: Vector3) -> void:
	for f in _faces:
		if f.bite != null and body == f.bite:
			_hit_crank(f)
			if f.siren != null:
				f.siren.haul()


func _hit_crank(f: Face) -> void:
	if not crank(f.id):
		wind(f.id)


# --- going ---

func _advance(f: Face, delta: float) -> void:
	if f.phase == Phase.SIREN and f.t >= f.siren_s:
		f.phase = Phase.FIRING
	_mark_ground(f, delta)
	if is_inside_tree() and f.phase != Phase.SLIDING:
		f.flight.step(get_tree(), f.place(), f.size, RUN_M, f.t + f.wound * f.siren_s)
	while f.shots < SHOTS and f.fired_s() >= f.shots * SHOT_GAP_S:
		if f.rock != null:
			f.rock.shot(f.shots)
		moment.emit(f.id, "shot", f.world(Vector3(0.0, -f.size.y * (1.0 - (f.shots + 0.5) / SHOTS), f.size.x)))
		f.shots += 1
	if f.phase == Phase.FIRING and f.fired_s() >= SLIDE_AT_S:
		f.phase = Phase.SLIDING
		_lid(f, false)
		for wall in f.walls:
			wall.collision_layer = 0
		moment.emit(f.id, "slide", f.world(Vector3(0.0, 0.0, f.size.x)))
	if f.phase != Phase.SLIDING:
		return
	_pose_strips(f)
	_run_out(f, delta)
	if f.fired_s() >= SLIDE_AT_S + _slide_s():
		_finish(f)
		moment.emit(f.id, "rest", f.world(Vector3(0.0, -f.size.y, f.size.x)))


func _pose_strips(f: Face) -> void:
	var p := f.local(_ball())
	for strip in f.strips:
		var share := clampf((f.fired_s() - SLIDE_AT_S - strip.wait_s) / FALL_S, 0.0, 1.0)
		strip.u = share * share
		var a := strip.tilt * strip.u
		strip.body.transform = Transform3D(f.basis * Basis(Vector3.RIGHT, a), f.world(Vector3(0.0, -strip.drop * strip.u, strip.z)))
		# Only a ball on top is carried. One under a strip is left alone: the slope is already its floor.
		var under := p.y < -strip.down(p.z - strip.z) - PLATE_M * 0.5
		strip.body.collision_layer = 0 if under or share >= 1.0 else 1
	if absf(p.x) < f.size.z * 0.5 and p.z > 0.0 and p.z < f.size.x and p.y > -f.down(p.z):
		f.ball_rides = true


# A red lane as long and as wide as the loose rock will run. It ends where the rock has come to, and is gone when it stops.
func _mark_ground(f: Face, delta: float) -> void:
	if f.mark == null or f.fired_s() < -MARK_S:
		return
	if not f.mark.visible:
		f.mark.appear()
		return
	# Where the rock has been the danger is over.
	if f.fired_s() > SLIDE_AT_S:
		f.mark.begin_at(_run_front(f) + BALL_R)
	f.mark.step(delta)


# Laying it walks the ground and can take longer than a frame, so it is done while the stage loads.
func _lay_mark(f: Face) -> void:
	if _ctx.get("terrain") == null:
		return
	var foot := f.world(Vector3(0.0, 0.0, f.size.x + 0.3))
	f.mark = Telegraph.secondary_lane(self, _ctx.terrain, Threat.Type.INSTANT, foot, f.basis.z, RUN_M, f.size.z, MARK_S + SLIDE_AT_S)
	# The rock's own dust is the blow.
	f.mark.lands_on_live = false
	f.mark.keep_low(MARK_UP_M)
	f.mark.stand_by()


func _clear_mark(f: Face) -> void:
	if f.mark != null:
		f.mark.queue_free()
		f.mark = null


# The front of loose rock runs out over the bench. Whoever it catches is hurt once and pushed along with it.
func _run_out(f: Face, delta: float) -> void:
	var front := _run_front(f)
	if front < 0.0:
		return
	var lead := f.size.x + front
	var in_wave := func(point: Vector3) -> bool:
		var p := f.local(point)
		return absf(p.x) < f.size.z * 0.5 and p.z > lead - RUN_WAVE_M and p.z < lead + BALL_R \
				and p.y < -f.size.y + 3.0 and p.y > -f.size.y - 3.0
	if not f.ball_rides and _run_speed(f) > 2.0 and in_wave.call(_ball() - Vector3.UP * BALL_R):
		_ctx.player.add_external_accel(f.basis.z * RUN_PUSH)
		if not f.ball_struck:
			f.ball_struck = true
			var hurt: Callable = _ctx.get("hurt", Callable())
			if hurt.is_valid():
				hurt.call(RUN_HARM, "blast")
	if is_inside_tree() and delta > 0.0:
		HazardHits.strike(get_tree(), in_wave, "blast", CRUSH_HARM, 14.0, f.struck,
			func(_feet: Vector3) -> Vector3: return f.basis.z + Vector3.UP * 0.4)


static func _run_front(f: Face) -> float:
	var u := clampf((f.fired_s() - SLIDE_AT_S) / RUN_S, 0.0, 1.0)
	return RUN_M * u * (2.0 - u)


static func _run_speed(f: Face) -> float:
	return 2.0 * RUN_M / RUN_S * (1.0 - clampf((f.fired_s() - SLIDE_AT_S) / RUN_S, 0.0, 1.0))


# The end state, with no harm and no moment. A retry comes straight here.
func _finish(f: Face) -> void:
	f.phase = Phase.DOWN
	_done[f.id] = true
	f.t = f.siren_s + SLIDE_AT_S + _slide_s()
	_lid(f, false)
	_clear_mark(f)
	for strip in f.strips:
		strip.body.collision_layer = 0
		strip.body.visible = false
	for wall in f.walls:
		wall.collision_layer = 0


# --- helpers ---

func _height(at: Vector3) -> float:
	return float(_ctx.height.call(at.x, at.z))


func _ball() -> Vector3:
	return _ctx.player.shown_position()


# While the block stands its top is the ground for everything that asks the terrain.
func _lid(f: Face, on: bool) -> void:
	f.lidded = on
	var lid: Callable = _ctx.get("lid", Callable())
	if lid.is_valid():
		var a := f.world(Vector3(-f.size.z * 0.5, 0.0, 0.0))
		var b := f.world(Vector3(f.size.z * 0.5, 0.0, f.size.x))
		lid.call("blast_" + f.id, Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)), f.origin.y if on else -INF)


# --- picture ---

func _draw(f: Face) -> void:
	var key := hash([int(_ctx.get("seed", 0)), f.id])
	var cuts := {"shots": SHOTS, "shot_gap_s": SHOT_GAP_S, "slide_at_s": SLIDE_AT_S, "run_m": RUN_M, "run_s": RUN_S}
	var tops: Array[Node3D] = []
	var waits := PackedFloat32Array()
	for strip in f.strips:
		tops.append(strip.body)
		waits.append(strip.wait_s)
	f.rock = BlastRock.new()
	f.rock.build(self, f.place(), f.size, tops, cuts, _bare_height.bind(f), ParkTerrain.overlay_material(f.ground), key)
	f.dust = BlastDust.new()
	f.dust.build(self, f.place(), f.size, waits, cuts, key + 1)
	f.siren = BlastSiren.new()
	add_child(f.siren)
	f.siren.transform = Transform3D(f.basis, f.post)
	f.siren.build()
	if _done.has(f.id):
		f.picture_s = PICTURE_S
		f.rock.rest()


# The picture has a clock of its own, because the dust hangs on after the rock has come to rest.
func _picture(f: Face, delta: float, ball: Vector3) -> void:
	if f.rock == null:
		return
	var seen := f.siren.global_transform.affine_inverse() * ball
	f.siren.step(delta, seen, f.basis.inverse() * _ctx.player.state.velocity, f.phase == Phase.SIREN)
	if f.shots == 0 or f.picture_s >= PICTURE_S:
		return
	f.picture_s = f.picture_s + delta if f.phase == Phase.DOWN else f.fired_s()
	f.dust.pose(f.picture_s)
	if f.picture_s >= PICTURE_S:
		f.rock.rest()
	else:
		f.rock.pose(f.picture_s)


# The ground without the block's lid on it.
func _bare_height(at: Vector3, f: Face) -> float:
	var lidded := f.lidded
	_lid(f, false)
	var y := _height(at)
	_lid(f, lidded)
	return y
