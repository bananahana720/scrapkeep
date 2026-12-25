extends Node3D

# The Flume's ride in the world: the trough and its trestle, the water, the spans that drop, and the push on the ball.
# Activities talks to it as it talks to SurgeCourse. It keeps running after the ride is over, so the water drains
# and the rest of the bridge comes down whether or not anybody is watching.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const TroughBridge := preload("res://src/world/trough_bridge.gd")
const TroughBurst := preload("res://src/world/trough_burst.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const SHELL := preload("res://src/world/trough_shell.gdshader")

const BENTS_PER_SPAN := 8
# The two raking posts of a bent, as the timber models have them: thickness, half their width at the top, how far under
# the floor line that is, and how much they spread per metre down.
const LEG_M := 0.72
const WALK_EVERY_M := 3.9
# How far before the bridge the walkway's boards are gone: its rail would stand in front of the failing legs.
const WALK_GAP_M := 95.0
# A leak springs at most this often, and where its leg is this long. trough_shell.gdshader keeps one in every cell.
const LEAK_EVERY_M := 29.0
const LEAK_TALL_M := Vector2(3.0, 40.0)
const LEAK_CELL_M := 12.0
const LEAK_CELLS := 90
const MUD_M := Vector2(4.5, 7.5)
const LEG_HALF_M := 6.0
const LEG_TOP_M := 1.62
const LEG_SPLAY := 0.16
# A dropped span breaks in two, and the stretch between the halves is gone, so the hollow can still be crossed.
const WRECK_SHARE := 0.40
const FALL_GRAVITY := 16.0
const HALF_LATE_S := 0.28
# The tallest trestle is well under the ground after falling this far.
const MIDDLE_GONE_M := 60.0
const WRECK_ROLL := 0.20
const WRECK_YAW := 0.16
const RIDE_LEAD_S := 0.75
const RIDE_LEAD_M := Vector2(13.0, 28.0)
const RIDE_LOOK_S := 0.5
const RIDE_TURN := 1.4
const MISSED_M := 80.0
# The lift throws this far ahead of itself, or this far into the mouth when there is no trough left to throw to.
const LIFT_AHEAD_M := 70.0
const LIFT_MOUTH_M := 16.0
const LIFT_DROP_M := 2.5
const ROUND_M := 14.0
const RECOCK_S := 6.0
# A held span falls clear of where the ball and the camera are, and of where they will be this much later.
const FALL_LOOK_S: Array[float] = [0.0, 0.6, 1.2, 1.8]
# What a half does to an enemy it comes down on, and how far from the middle of a half it can still be.
const CRUSH_FORCE := 240.0
const CRUSH_TOSS := 14.0
const NEAR_M := 60.0
# So near under it, a camera has it coming down on itself.
const LENS_UNDER_M := 0.5
# What lies on the ground stays a body for a slow ball. From this speed on it goes to pieces before a blow that would
# take more than this share of the speed.
const RAMS_MPS := 11.5
const RAM_TAKES := 0.05
const RAM_LOOK_TICKS := 3.0
const RAM_TOUCH_M := 0.05
# Only what has come down of the trough is on this layer, so that the look ahead sees nothing else.
const WRECK_LAYER := 1 << 24
# A half that lands across the way of the ball within this long bursts as if it had landed on it.
const LAND_LOOK_S: Array[float] = [0.0, 0.1, 0.2, 0.3, 0.4, 0.5]

# Makes the node that shows the flood. Presentation sets it, so a game without pictures runs the same ride.
static var _flood_view := Callable()
# Makes what bakes and shows the timber. Without it the trestle can be run into and is not drawn.
static var _timber_view := Callable()

# Where its wood can be, seen from above: for each square of the plan this wide, the lowest and the highest that
# anything between the walls can be. A square that is not listed has no trough over or under it.
const SQUARE_M := 1.0
const MAPPED_EVERY_M := 0.6
# So much further than the wall, under the floor and over the wall a square still counts.
const SPARE_M := 1.0
var _wood: Dictionary[Vector2i, Vector2] = {}
var model: TroughRide
var trough: Trough

var _ctx
var _ground := Callable()
var _spans: Array[Span] = []
# One body carries the whole running surface. Between two bodies the physics keeps the edges of a joint, and a fast ball trips on them.
var _deck: StaticBody3D
# The spans that break in front of the rider, or null. Their places in `_spans` stay empty.
var _bridge: TroughBridge
var _burst: TroughBurst
var _flood: Node3D
var _timber: RefCounted
var _task := -1
var _baked := {}
var _recock := 0.0
var _owed := 0
var _ram_shape := SphereShape3D.new()
var _groaned := false
var _lift := Vector3.INF
var _lift_armed := false
# How far along the trough and along the ground below it the lift stands.
var _lift_past := Vector2.ZERO


class Span extends Node3D:
	var deck: CollisionShape3D
	var legs: StaticBody3D
	var halves: Array[Node3D] = []
	var middle: Node3D
	var rests: Array[Transform3D] = []
	var wrecks: Array[StaticBody3D] = []
	var smashed: Array[bool] = []
	var falling := -1.0


static func reset_for_tests() -> void:
	_flood_view = Callable()
	_timber_view = Callable()


static func set_flood_view(make: Callable) -> void:
	_flood_view = make


static func set_timber_view(make: Callable) -> void:
	_timber_view = make


func setup(ctx_ref, row: Dictionary, threaded: bool) -> void:
	add_to_group(&"crane_shut_places")
	name = "TroughCourse"
	top_level = true
	transform = Transform3D.IDENTITY
	_ctx = ctx_ref
	_ground = Callable(_ctx.terrain, "height")
	trough = Trough.from_row(row)
	trough.seat_mouth(_ground)
	trough.seat_ground_line(_ground)
	_map_wood()
	model = TroughRide.new(trough)
	if _timber_view.is_valid():
		_timber = _timber_view.call()
	var bents := _bents()
	_spring_leaks(bents)
	var bake := _bake.bind(trough, _wreck_frames(), bents, _hoops(), _walks(), _timber, _edge_drop(), _baked)
	if threaded:
		_task = WorkerThreadPool.add_task(bake, false, "trough")
	else:
		bake.call()
		_attach()


func _exit_tree() -> void:
	_tell_the_screen(false)
	if _ctx != null and is_instance_valid(_ctx.camera) and _ctx.camera.channel == _keep_lens:
		_ctx.camera.channel = Callable()
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _wreck_frames() -> Array:
	var out := []
	for i in trough.spans.size():
		var span := trough.spans[i]
		var length := span.y - span.x
		for half in 2:
			var from := span.x if half == 0 else span.y - length * WRECK_SHARE
			var mid := from + length * WRECK_SHARE * 0.5
			out.append({"from": from, "to": from + length * WRECK_SHARE, "frame": Transform3D(Basis.IDENTITY, trough.line.at(mid))})
	return out


# The breaking span and the one before it, which trough_bridge.gd carries.
static func _in_bridge(of: Trough, i: int) -> bool:
	return of.break_span > 0 and (i == of.break_span or i == of.break_span - 1)


# How far the water falls off the edge the breaking span leaves.
func _edge_drop() -> float:
	if trough.break_span < 0:
		return 0.0
	var edge := trough.line.at(trough.spans[trough.break_span].x)
	var foot := edge + trough.line.tangent(trough.spans[trough.break_span].x) * Trough.FALL_MPS * 2.0
	return maxf(edge.y - float(_ground.call(foot.x, foot.z)), 4.0)


# Under every span, each with the ground its feet stand on.
func _bents() -> Array:
	return trough.spans.map(func(span: Vector2) -> Array:
		return trough.bents(span.x, span.y, ceili((span.y - span.x) / TroughBridge.BENT_EVERY_M) if _in_bridge(trough, trough.spans.find(span)) else BENTS_PER_SPAN).map(func(bent: Dictionary) -> Dictionary:
			var at: Vector3 = bent.at
			var side: Vector3 = bent.side
			var feet: Array[Vector3] = []
			var under: Array[float] = []
			for way: float in [-1.0, 1.0]:
				var leg_y := float(_ground.call(at.x, at.z))
				var foot := Vector3.ZERO
				for _it in 4:
					foot = at + side * way * (LEG_HALF_M + (at.y - LEG_TOP_M - leg_y) * LEG_SPLAY)
					leg_y = float(_ground.call(foot.x, foot.z))
				foot.y = leg_y
				feet.append(foot)
				under.append(_timber.feet.burial_for(foot, side, _ground) if _timber != null else 0.0)
			bent["feet"] = feet
			bent["under"] = under
			bent["tall"] = at.y - minf(feet[0].y, feet[1].y)
			bent["frame"] = _upright(bent)
			return bent))


static func _upright(bent: Dictionary) -> Transform3D:
	return Transform3D(Basis(bent.side, Vector3.UP, bent.side.cross(Vector3.UP)), bent.at)


# The iron hoops of every span, in the same shape as its bents.
func _hoops() -> Array:
	return trough.spans.map(func(span: Vector2) -> Array:
		return trough.hoops(span.x, span.y).map(func(hoop: Dictionary) -> Dictionary:
			hoop["frame"] = _upright(hoop)
			hoop["share"] = (hoop.d - span.x) / (span.y - span.x)
			return hoop))


# The walkway beside every span, in stretches short enough to follow its bends.
func _walks() -> Array:
	return trough.spans.map(func(span: Vector2) -> Array:
		var count := ceili((span.y - span.x) / WALK_EVERY_M)
		var step := (span.y - span.x) / count
		var places := trough.bents(span.x - step * 0.5, span.y + step * 0.5, count + 1)
		return range(count).map(func(i: int) -> Dictionary:
			var a := _upright(places[i])
			return {"frame": a, "to": a.affine_inverse() * _upright(places[i + 1]), "walls": places[i].walls, "to_walls": places[i + 1].walls,
				"walk": int(places[i].d), "d": places[i].d + step * 0.5, "share": (i + 0.5) / count}).filter(_has_boards))


func _has_boards(walk: Dictionary) -> bool:
	if trough.break_span < 0:
		return true
	var bridge := trough.spans[trough.break_span]
	return walk.d < bridge.x - WALK_GAP_M or walk.d > bridge.y


# Here and there water runs out at a joint and down one leg to the ground.
func _spring_leaks(bents: Array) -> void:
	var last := 0.0
	for i in bents.size():
		if _in_bridge(trough, i):
			continue
		for bent: Dictionary in bents[i]:
			if bent.d - last < LEAK_EVERY_M or bent.tall < LEAK_TALL_M.x or bent.tall > LEAK_TALL_M.y:
				continue
			last = bent.d
			var side := int(bent.d) % 2
			bent["wet"] = Vector2(1.0 - side, side)


# The bents of a span's first half, its middle and its second half, in the frame that piece is drawn in.
static func _timber_pieces(of: Trough, timber: RefCounted, bents: Array, hoops: Array, walks: Array, frames: Array) -> Array:
	var out := []
	for i in bents.size():
		if _in_bridge(of, i):
			out.append_array([null, null, null])
			continue
		var pieces := [[], [], []]
		for k: int in bents[i].size():
			var share := (k + 0.5) / (bents[i] as Array).size()
			pieces[_piece_at(share)].append({"frame": bents[i][k].frame, "tall": bents[i][k].tall, "walls": bents[i][k].walls, "wet": bents[i][k].get("wet", Vector2.ZERO)})
		for hoop: Dictionary in hoops[i]:
			pieces[_piece_at(hoop.share)].append({"frame": hoop.frame, "walls": hoop.walls, "band": true})
		for walk: Dictionary in walks[i]:
			pieces[_piece_at(walk.share)].append(walk.duplicate())
		for part in 3:
			var origin: Transform3D = Transform3D.IDENTITY if part == 1 else frames[i * 2 + (part >> 1)].frame
			for bent: Dictionary in pieces[part]:
				bent.frame = origin.affine_inverse() * (bent.frame as Transform3D)
			out.append(timber.bake(pieces[part]))
	return out


static func _piece_at(share: float) -> int:
	return 0 if share < WRECK_SHARE else (2 if share > 1.0 - WRECK_SHARE else 1)


static func _bake(of: Trough, frames: Array, bents: Array, hoops: Array, walks: Array, timber: RefCounted, edge_drop: float, out: Dictionary) -> void:
	out["bents"] = bents
	out["timber"] = _timber_pieces(of, timber, bents, hoops, walks, frames) if is_instance_valid(timber) else []
	out["footings"] = bents.map(func(row: Array) -> ArrayMesh:
		var feet := []
		for bent: Dictionary in row:
			if float(bent.tall) >= LEG_TOP_M:
				feet.append_array([[bent.feet[0], bent.side, bent.under[0]], [bent.feet[1], bent.side, bent.under[1]]])
		return null if feet.is_empty() else timber.feet.bake(feet)) if is_instance_valid(timber) else []
	out["mouth"] = _shape_and_mesh(of.piece(of.mouth_m, of.spans[0].x))
	var in_bridge := range(of.spans.size()).map(func(i: int) -> bool: return _in_bridge(of, i))
	out["spans"] = range(of.spans.size()).map(func(i: int) -> ConcavePolygonShape3D:
		return null if in_bridge[i] else _shape(of.piece(of.spans[i].x, of.spans[i].y).faces))
	out["halves"] = range(frames.size()).map(func(k: int) -> Array:
		return [] if in_bridge[k >> 1] else _shape_and_mesh(of.piece(frames[k].from, frames[k].to, frames[k].frame)))
	out["middles"] = range(of.spans.size()).map(func(i: int) -> Array:
		if in_bridge[i]:
			return []
		var span := of.spans[i]
		var length := span.y - span.x
		return _shape_and_mesh(of.piece(span.x + length * WRECK_SHARE, span.y - length * WRECK_SHARE)))
	if of.break_span > 0:
		var near := of.break_span - 1
		out["bridge"] = TroughBridge.bake(of, bents.slice(near, near + 2), hoops.slice(near, near + 2), timber)
	out["burst"] = TroughBurst.bake(of, timber)
	out["fall"] = _mesh(of.fall_sheet(edge_drop)) if of.break_span >= 0 else null
	out["water"] = [_mesh(Trough.sheet(of.line, 0.0, of.lean)), _mesh(Trough.sheet(of.ground_line, 0.0))]


static func _shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


static func _mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _shape_and_mesh(piece: Dictionary) -> Array:
	return [_shape(piece.faces), _mesh(piece.arrays)]


func ready_to_ride() -> bool:
	return _deck != null


func _attach() -> void:
	var shell := ShaderMaterial.new()
	shell.shader = SHELL
	if _timber != null:
		_timber.dress_shell(shell)
	var deck := _solid("TroughDeck", _baked.mouth[0])
	deck.add_child(_view(_baked.mouth[1], shell))
	for i in trough.spans.size():
		_spans.append(null if _in_bridge(trough, i) else _build_span(i, shell))
		if _spans[i] != null:
			deck.add_child(_spans[i].deck)
	if _baked.has("bridge"):
		_bridge = TroughBridge.new()
		add_child(_bridge)
		_bridge.setup(trough, _baked.bridge, deck, shell, _timber, _ground, func(fact: String, at: Vector3) -> void: _ctx.events.world_fact.emit(fact, at))
	_burst = TroughBurst.new()
	add_child(_burst)
	_burst.setup(trough, _baked.burst, _timber, _ground)
	if _bridge != null:
		_bridge.bursts = _bursts
		_bridge.mark_wrecks(WRECK_LAYER)
	_ram_shape.radius = TroughRide.BALL_M + RAM_TOUCH_M
	_deck = deck
	add_child(_deck)
	if _timber != null:
		_show_ground(shell)
	if _flood_view.is_valid():
		_flood = _flood_view.call()
		add_child(_flood)
		_flood.setup(trough, _baked.water, _baked.fall, shell)
	_baked.clear()
	if _ctx.camera != null:
		_ctx.camera.channel = _keep_lens


func _keep_lens(eye: Vector3, ball: Vector3, looks: Vector3) -> Vector3:
	return trough.eye_inside(eye, ball, looks, model.sag, model.tip)


func _solid(title: String, shape: Shape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.add_child(_holder(shape))
	return body


func _holder(shape: Shape3D) -> CollisionShape3D:
	var holder := CollisionShape3D.new()
	holder.shape = shape
	return holder


func _view(mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	return view


func _build_span(i: int, shell: ShaderMaterial) -> Span:
	var span := Span.new()
	span.name = "Span%d" % (i + 1)
	add_child(span)
	span.deck = _holder(_baked.spans[i])
	span.legs = StaticBody3D.new()
	span.legs.name = "Legs"
	span.add_child(span.legs)
	var reach := trough.spans[i]
	var share := (reach.y - reach.x) * WRECK_SHARE
	for half in 2:
		var baked: Array = _baked.halves[i * 2 + half]
		var from := reach.x if half == 0 else reach.y - share
		var middle := trough.line.at(from + share * 0.5)
		var node := Node3D.new()
		node.name = "Half%d" % (half + 1)
		span.add_child(node)
		node.position = middle
		node.add_child(_view(baked[1], shell))
		_show_timber(i * 3 + half * 2, node)
		var rest := _rest(from, share, i * 2 + half)
		span.halves.append(node)
		span.rests.append(rest)
		var wreck := _solid("Wreck%d" % (half + 1), baked[0])
		wreck.collision_layer |= WRECK_LAYER
		(wreck.get_child(0) as CollisionShape3D).disabled = true
		span.add_child(wreck)
		wreck.transform = rest
		span.wrecks.append(wreck)
		span.smashed.append(i >= trough.spans.size() - trough.held_spans or _across_the_way_down(rest, trough.line.tangent(from + share * 0.5), share))
	var middle_view := _view(_baked.middles[i][1], shell)
	span.middle = Node3D.new()
	span.middle.name = "Middle"
	span.add_child(span.middle)
	span.middle.add_child(middle_view)
	_show_timber(i * 3 + 1, span.middle)
	_stand_legs(_baked.bents[i], span.legs)
	return span


# Lying on the ground below, tipped over, following the slope it landed on.
func _rest(from: float, length: float, seed_n: int) -> Transform3D:
	var middle := trough.line.at(from + length * 0.5)
	var along := trough.line.tangent(from + length * 0.5)
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var reach := flat * length * 0.42
	var ahead: float = _ground.call(middle.x + reach.x, middle.z + reach.z)
	var behind: float = _ground.call(middle.x - reach.x, middle.z - reach.z)
	var way := 1.0 if seed_n % 2 == 0 else -1.0
	var pitch := atan2(ahead - behind, reach.length() * 2.0) - asin(clampf(along.y, -1.0, 1.0))
	var right := flat.cross(Vector3.UP).normalized()
	var turn := Basis(Vector3.UP, WRECK_YAW * way) * Basis(right, pitch) * Basis(flat, WRECK_ROLL * way)
	var floor_y := maxf((ahead + behind) * 0.5, _ground.call(middle.x, middle.z))
	return Transform3D(turn, Vector3(middle.x, floor_y - 0.6, middle.z))


# A half that would lie across the second ride goes to pieces instead, so the way down is never walled off. So does every
# held one, which comes down among the ways round the drum.
func _across_the_way_down(rest: Transform3D, along: Vector3, length: float) -> bool:
	for i in 5:
		var p := rest.origin + rest.basis * along * length * (i * 0.25 - 0.5)
		if absf(trough.ground_line.locate(p).y) < TroughRide.GROUND_HALF_M + trough.radius:
			return true
	return false


func _show_timber(piece: int, parent: Node3D) -> void:
	if _timber != null and _baked.timber[piece] != null:
		parent.add_child(_timber.view(_baked.timber[piece]))


# What stays where it is when the trough comes down.
func _show_ground(shell: ShaderMaterial) -> void:
	for i in _baked.footings.size():
		var mesh: ArrayMesh = _baked.footings[i]
		if mesh == null:
			continue
		var label := "Footings_Span%d" % (i + 1)
		add_child(_timber.feet.view(mesh, _timber, label))
		var faces: PackedVector3Array = _timber.feet.stone_faces(mesh)
		if not faces.is_empty():
			add_child(_solid("%s_Body" % label, _shape(faces)))
	var leaks := PackedFloat32Array()
	leaks.resize(LEAK_CELLS)
	for row: Array in _baked.bents:
		for bent: Dictionary in row:
			if not bent.has("wet"):
				continue
			var side := int(bent.wet.y)
			leaks[int(bent.d / LEAK_CELL_M)] = bent.d * (side * 2.0 - 1.0)
			var luck := fmod(bent.d * 0.37, 1.0)
			add_child(_timber.feet.puddle(bent.feet[side], lerpf(MUD_M.x, MUD_M.y, luck), luck, _ground))
	shell.set_shader_parameter("leaks", leaks)


func _stand_legs(bents: Array, body: StaticBody3D) -> void:
	for bent: Dictionary in bents:
		if bent.tall < LEG_TOP_M:
			continue
		for i in 2:
			var top: Vector3 = bent.at + bent.side * (LEG_HALF_M * (i * 2.0 - 1.0)) + Vector3.DOWN * LEG_TOP_M
			var foot: Vector3 = bent.feet[i] + Vector3.DOWN * 0.5
			var shape := BoxShape3D.new()
			shape.size = Vector3(LEG_M, foot.distance_to(top), LEG_M)
			var holder := _holder(shape)
			body.add_child(holder)
			holder.transform = _beam(foot, top, LEG_M).orthonormalized()


static func _beam(a: Vector3, b: Vector3, thick: float) -> Transform3D:
	var up := (b - a).normalized()
	var across := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(across * thick, b - a, across.cross(up) * thick), (a + b) * 0.5)


# The water of the next ride comes from close behind the ball that starts it.
func settle() -> void:
	model.comes_behind(_ctx.player.ball_position())


# Whether the ball is where the ride starts. Nothing starts while the last water is still running out.
func starts(ball: Vector3) -> bool:
	return ready_to_ride() and model.phase == TroughRide.DRY and model.enters(ball)


# The ride pushes the ball from its own step, so Activities adds nothing.
func shove(_ball: Vector3, _velocity: Vector3) -> Vector3:
	return Vector3.ZERO


func show_live(_live: bool, _pulse: float) -> void:
	pass


# Along the fast water, a little way ahead.
func lead_point(ball: Vector3, ahead: float) -> Vector3:
	var over := model.line()
	var speed: float = _ctx.player.state.velocity.length()
	var at := over.locate(ball)
	# Beside the mouth, or already past it on the outside: back round to the front.
	if not model.on_ground_line and at.x > trough.mouth_m - 4.0 and at.x < trough.mouth_m + MISSED_M and absf(at.y) > trough.inside_half(at.x):
		return over.at(trough.mouth_m - ROUND_M)
	var d := at.x + minf(ahead, clampf(speed * RIDE_LEAD_S, RIDE_LEAD_M.x, RIDE_LEAD_M.y))
	if model.on_ground_line and _lift_armed and at.x < _lift_past.y:
		return _lift
	if model.on_ground_line or d < trough.mouth_m + trough.mouth_len_m:
		return over.at(d)
	return trough.on_wall(d, trough.lean(d))


# Which way a rider holds the stick to climb to the fast water and stay there, or zero for a ball outside the walls.
# The bot rides by this; the game never does.
func ride_wish(ball: Vector3) -> Vector3:
	var over := model.line()
	var at := over.locate(ball)
	if not model.on_ground_line and (at.x < trough.mouth_m or absf(at.y) > maxf(trough.inside_half(at.x), trough.radius + trough.flat) or at.z < -1.0):
		return Vector3.ZERO
	var velocity: Vector3 = _ctx.player.state.velocity
	var along := over.tangent(at.x)
	var side := over.side(at.x)
	var turn := clampf(-at.y * 0.12, -1.0, 1.0)
	if not model.on_ground_line and at.x > trough.mouth_m + trough.mouth_len_m:
		var angle := trough.angle_of(at)
		var climb := velocity.dot(side * cos(angle) + Vector3.UP * sin(angle)) / trough.radius
		turn = clampf((trough.lean(at.x + velocity.length() * RIDE_LOOK_S) - angle) * 2.0 - climb * 0.4, -1.0, 1.0)
	return along.rotated(Vector3.UP, -turn * RIDE_TURN)


# The end of the ride, whichever way the ball goes down.
func goal_point() -> Vector3:
	return trough.line.at(trough.line.total)


func next_gate_point() -> Vector3:
	var i: int = clampi(model.next_gate, 0, model.gates.size() - 1)
	return Vector3(model.gates[i].x, model.gate_heights[i], model.gates[i].y)


func _physics_process(delta: float) -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_attach()
	if _deck == null:
		return
	_burst.step(delta)
	_step_falls(delta)
	if _bridge != null:
		_bridge.step(delta, model)
	_ram(delta)
	var ball: Vector3 = _ctx.player.ball_position()
	_aim_lift()
	_tell_the_screen(model.phase == TroughRide.RUNNING and not model.finished())
	if model.phase == TroughRide.RUNNING:
		var velocity: Vector3 = _ctx.player.state.velocity
		_ctx.player.add_external_accel(EventDirector.never_brake(model.push(ball, velocity), velocity))
		if model.caught:
			_ctx.player.soak(delta)
		# Activities stops asking once the ride is decided. The water still has to run out.
		if model.finished():
			model.step(delta, ball, velocity)
	var groans := model.groans(ball)
	if groans and not _groaned:
		_ctx.events.world_fact.emit("trestle_groan", trough.line.at(trough.spans[trough.break_span].x))
	_groaned = groans
	if model.phase != TroughRide.DRY:
		var dropped := model.drop_span(delta, ball)
		if dropped >= 0:
			_drop(dropped)
	if _owed > 0:
		_drop_owed()
	if model.over() and model.standing() == 0:
		_recock += delta
		if _recock >= RECOCK_S:
			_recock = 0.0
			model.ready_again()


# Onto the trough ahead while a fallen ball rides below it, into the mouth between rides, and nowhere otherwise:
# nobody who is on the way down gets thrown back.
func _aim_lift() -> void:
	var to := Vector3.ZERO
	var heading := Vector3.ZERO
	if model.phase == TroughRide.DRY:
		to = trough.line.at(trough.mouth_m + LIFT_MOUTH_M)
		heading = trough.line.tangent(trough.mouth_m + LIFT_MOUTH_M)
	elif model.on_ground_line and not model.finished() and _lift_past != Vector2.ZERO:
		var d := _lift_past.x + LIFT_AHEAD_M
		var span := model.span_at(d)
		if span >= 0 and model.fallen[span] == 0:
			to = trough.line.at(d)
			heading = trough.line.tangent(d)
	var world = _ctx.root.get("world") if _ctx.root != null else null
	if trough.lift_id == "" or world == null:
		return
	_lift_armed = heading != Vector3.ZERO
	_lift = world.aim_lift(trough.lift_id, to + Vector3.UP * LIFT_DROP_M, heading)
	if _lift_past == Vector2.ZERO and _lift != Vector3.INF:
		_lift_past = Vector2(trough.line.locate(_lift).x, trough.ground_line.locate(_lift).x)


# During the ride only danger speaks. Cards wait until it is over.
func _tell_the_screen(on: bool) -> void:
	var screen = _ctx.get("screen_busy") if _ctx != null else null
	if is_instance_valid(screen) and screen.has_method("ride"):
		screen.ride("trough %d" % get_instance_id(), on)


func _process(delta: float) -> void:
	if _flood != null:
		_flood.show_ride(model, _ctx.player.shown_position(), _ctx.player.state.velocity, delta)
		_flood.show_bow(model.sag, model.tip)
		_flood.show_lift(_lift if _lift_armed else Vector3.INF, model.on_ground_line)


# For the fight at the end of the ride: one of the held spans comes down, as soon as one is clear of the player.
func drop_next_span() -> void:
	_owed = mini(_owed + 1, model.held_standing())


# This span comes down now, whoever is near.
func bring_down(i: int) -> void:
	model.fallen[i] = 1
	_drop(i)


func _drop_owed() -> void:
	var velocity: Vector3 = _ctx.player.state.velocity
	var places: Array[Vector3] = []
	for late in FALL_LOOK_S:
		places.append(_ctx.player.ball_position() + velocity * late)
		if _ctx.camera != null:
			places.append(_ctx.camera.cam.global_position + velocity * late)
	var i := model.drop_held(places)
	if i >= 0:
		_owed -= 1
		_drop(i)


func _drop(i: int) -> void:
	var reach := trough.spans[i]
	_ctx.events.world_fact.emit("trestle_landed", trough.line.at((reach.x + reach.y) * 0.5))
	if _in_bridge(trough, i):
		_bridge.fall(i)
		return
	var span := _spans[i]
	span.falling = 0.0
	span.deck.disabled = true
	for child in span.legs.get_children():
		(child as CollisionShape3D).disabled = true


func _step_falls(delta: float) -> void:
	for span in _spans:
		if span == null or span.falling < 0.0:
			continue
		span.falling += delta
		var i := _spans.find(span)
		# The stretch between the halves drops straight through and is gone. Nothing of it lies in the hollow.
		var sunk := 0.5 * FALL_GRAVITY * span.falling * span.falling
		span.middle.position.y = -sunk
		span.middle.visible = sunk < MIDDLE_GONE_M
		var moving := span.middle.visible
		for half in 2:
			var node := span.halves[half]
			var late := span.falling - half * HALF_LATE_S
			if late <= 0.0:
				moving = true
				continue
			var from := trough.line.at(_half_middle(i, half))
			var rest := span.rests[half]
			var height := maxf(from.y - rest.origin.y, 0.1)
			var share := clampf(late / sqrt(2.0 * height / FALL_GRAVITY), 0.0, 1.0)
			var at := from.lerp(rest.origin, share * share)
			at.y = maxf(from.y - 0.5 * FALL_GRAVITY * late * late, rest.origin.y)
			node.transform = Transform3D(Basis.IDENTITY.slerp(rest.basis, pow(share, 4.0)), at)
			var wreck := span.wrecks[half].get_child(0) as CollisionShape3D
			# One that has landed is solid and stays: in pieces it would leave a wall that nobody sees.
			if node.visible and wreck.disabled and _bursts(_half_reach(i, half), Transform3D(Basis.IDENTITY, from), node.transform, share >= 1.0):
				node.visible = false
			if share < 1.0:
				moving = true
			elif node.visible and wreck.disabled:
				wreck.disabled = span.smashed[half]
				node.visible = not span.smashed[half]
				_ctx.events.world_fact.emit("trestle_wrecked", rest.origin + Vector3.UP * 2.0)
		if not moving:
			span.falling = -1.0


# Whether this falling half has come down on somebody. Then it has gone to pieces, and the caller takes it away.
func _bursts(reach: Vector2, stands: Transform3D, now: Transform3D, lands: bool) -> bool:
	var ball: Vector3 = _ctx.player.ball_position()
	var velocity: Vector3 = _ctx.player.state.velocity
	var on_ball := (LAND_LOOK_S if lands else LAND_LOOK_S.slice(0, 1)).any(func(late: float) -> bool:
		return TroughBurst.covers(trough, reach, stands, now, ball + Vector3(velocity.x, 0.0, velocity.z) * late))
	# It never comes down through the picture. A lens that is still up in the trough is not under it.
	on_ball = on_ball or _ctx.camera != null and TroughBurst.covers(trough, reach, stands, now, _ctx.camera.cam.global_position, LENS_UNDER_M)
	var under := _enemies_under(reach, stands, now)
	if not on_ball and under.is_empty():
		return false
	if on_ball:
		_break_up(reach, stands, now, ball, velocity)
	else:
		_break_up(reach, stands, now, under[0].global_position, Vector3.ZERO)
	for enemy in under:
		_crush(enemy, now.origin)
	return true


# Speed is never lost on a piece of rotten timber: one that has landed goes to pieces under a fast ball that hits it.
func _ram(delta: float) -> void:
	var velocity: Vector3 = _ctx.player.state.velocity
	if velocity.length() < RAMS_MPS:
		return
	var wreck := _rammed(velocity, velocity * delta * RAM_LOOK_TICKS)
	if wreck == null:
		return
	for i in _spans.size():
		var half := _spans[i].wrecks.find(wreck) if _spans[i] != null else -1
		if half >= 0:
			_shatter(_half_reach(i, half), Transform3D(Basis.IDENTITY, trough.line.at(_half_middle(i, half))), _spans[i].halves[half], wreck)
			return
	var piece = _bridge.piece_of(wreck) if _bridge != null else null
	if piece != null:
		_shatter(piece.reach, piece.stands, piece.node, wreck)


# The piece on the ground that would slow the ball on this way, or null. The look along the way does not see what the
# ball touches already, so that is asked first.
func _rammed(velocity: Vector3, way: Vector3) -> StaticBody3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ram_shape
	query.collision_mask = WRECK_LAYER
	query.transform.origin = _ctx.player.ball_position()
	var space := get_world_3d().direct_space_state
	var hit := space.get_rest_info(query)
	if hit.is_empty() or blow_takes(velocity, hit.normal) < RAM_TAKES:
		query.motion = way
		var free := space.cast_motion(query)
		if free.is_empty() or free[1] >= 1.0:
			return null
		query.transform.origin += way * free[1]
		query.motion = Vector3.ZERO
		hit = space.get_rest_info(query)
	if hit.is_empty() or blow_takes(velocity, hit.normal) < RAM_TAKES:
		return null
	return instance_from_id(hit.collider_id) as StaticBody3D


# The share of its speed a ball loses on a face with this normal. Under a face that leans over it the ball cannot give
# way downwards, the ground is there: it is stopped as by an upright one.
static func blow_takes(velocity: Vector3, normal: Vector3) -> float:
	if normal.y < 0.0:
		velocity.y = 0.0
		normal.y = 0.0
	var into := maxf(-velocity.normalized().dot(normal.normalized()), 0.0)
	return 1.0 - sqrt(maxf(1.0 - into * into, 0.0))


# In pieces round a ball that rolls like this, and told where they are seen and heard: beside its way, never on it.
func _break_up(reach: Vector2, stands: Transform3D, now: Transform3D, ball: Vector3, velocity: Vector3) -> void:
	_ctx.events.world_fact.emit("trestle_wrecked", _burst.burst(reach, stands, now, ball, velocity))


func _shatter(reach: Vector2, stands: Transform3D, node: Node3D, wreck: StaticBody3D) -> void:
	_break_up(reach, stands, node.transform, _ctx.player.ball_position(), _ctx.player.state.velocity)
	node.visible = false
	(wreck.get_child(0) as CollisionShape3D).disabled = true


func _enemies_under(reach: Vector2, stands: Transform3D, now: Transform3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for enemy: Node3D in get_tree().get_nodes_in_group("enemy"):
		if not DamageDoor.dead(enemy) and not SiltBoil.set_piece(enemy) and enemy.global_position.distance_squared_to(now.origin) < NEAR_M * NEAR_M \
				and TroughBurst.covers(trough, reach, stands, now, enemy.global_position):
			out.append(enemy)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.get_instance_id() < b.get_instance_id())
	return out


# Through the game's own hit path, so scrap, sound and tally are those of a smash by the player, who set this off by
# riding. What judges its own hits, a Warden or a boss, is left to its own fight.
func _crush(enemy: Node3D, from: Vector3) -> void:
	if enemy.has_method("judge_hit") or _ctx.spawner == null:
		return
	var away := (enemy.global_position - from) * Vector3(1.0, 0.0, 1.0)
	enemy.knock(away.normalized() + Vector3.UP * 0.4, CRUSH_TOSS)
	_ctx.spawner.strike(enemy, "debris", CRUSH_FORCE, "", "debris:trough")


func _half_reach(i: int, half: int) -> Vector2:
	var reach := trough.spans[i]
	var share := (reach.y - reach.x) * WRECK_SHARE
	return Vector2(reach.x, reach.x + share) if half == 0 else Vector2(reach.y - share, reach.y)


func _half_middle(i: int, half: int) -> float:
	var reach := _half_reach(i, half)
	return (reach.x + reach.y) * 0.5


# A crane takes no place that reaches into the trough: from its mouth to its end it is the ball's way, ridden or
# not, and what has come down of it is rolled on too.
func shuts(place: Vector3, body: float) -> bool:
	return trough.room_inside(place) > -body


# How far a place between the walls lies under the higher edge, as the trough stands now (Trough.under_edge). Cheap
# wherever the map of its wood says no, so that a whole flight can be asked about.
func under_edge(place: Vector3) -> float:
	var square: Variant = _wood.get(Vector2i(floori(place.x / SQUARE_M), floori(place.z / SQUARE_M)))
	if square == null or place.y < square.x or place.y > square.y:
		return 0.0
	return trough.under_edge(place, model.fallen)


func _map_wood() -> void:
	var d := 0.0
	while true:
		var at := trough.line.at(d)
		var across := (trough.line.tangent(d) * Vector3(1.0, 0.0, 1.0)).normalized().cross(Vector3.UP)
		var half := trough.half_width(d) + Trough.THICK_M + SPARE_M
		var low := at.y - Trough.THICK_M - SPARE_M
		var high := at.y + trough.wall_height() + SPARE_M
		var off := -half
		while off <= half:
			var place := at + across * off
			var key := Vector2i(floori(place.x / SQUARE_M), floori(place.z / SQUARE_M))
			var had: Vector2 = _wood.get(key, Vector2(low, high))
			_wood[key] = Vector2(minf(had.x, low), maxf(had.y, high))
			off += MAPPED_EVERY_M
		if d >= trough.line.total:
			break
		d = minf(d + MAPPED_EVERY_M, trough.line.total)
