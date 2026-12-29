extends Node3D
## The loads of the mines: each hangs on timber and falls when enough of it is knocked out.
## A row says what, where and which way. What the ball knocks out are ordinary destructibles,
## so nothing here ever writes the ball's velocity. Every motion is a function of the time
## since the fall began, so it ends the same at any physics rate.

const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const MineTrack := preload("res://src/world/mine_track.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const GroundLie := preload("res://src/world/ground_lie.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

const MODELS := "res://assets/models/world_two/%s.glb"
const LOG_MODEL := "res://assets/models/world_two/camp_prop_crew_log.glb"
const SURFACE_WORLD := 2
const BALL_R := 1.0
## Half a second of creak and dust before anything moves.
const WARN_S := {"rail_cart": 0.0, "ore_cart": 0.0, "drop_deck": 0.5, "ore_bin": 0.45, "shored_brow": 0.55, "log_rick": 0.2, "roof_slab": 0.5, "shoring_set": 0.3}
const LAND_SOUND := {"rail_cart": "rockfall_boom", "ore_cart": "chain_crash", "drop_deck": "prop_crew_collapse", "ore_bin": "rockfall_boom",
	"shored_brow": "rockfall_boom", "log_rick": "destructible_timber", "roof_slab": "rockfall_boom",
	"shoring_set": "prop_crew_collapse"}
const DUST := {"rail_cart": "iron", "ore_cart": "iron", "drop_deck": "timber", "ore_bin": "rock", "shored_brow": "rock", "log_rick": "timber", "roof_slab": "rock", "shoring_set": "timber"}
const CRUSH_FORCE := 240.0
const LOG_FORCE := 90.0
const SHAKE_REACH_M := 70.0
## Below this rise a caught ball is lifted onto what fell; above it, it is set out to the side.
const LIFT_MAX_M := 4.0

const DECK_SIZE := Vector3(16.0, 0.74, 24.0)
const DECK_FALL_S := 0.7
const DECK_SAG_DEG := 2.0
const DECK_TILT_DEG := Vector2(8.0, 35.0)
const PROP_M := 6.0
const PROP_SPOTS := [Vector2(-6.5, 7.0), Vector2(6.5, 7.0), Vector2(-6.5, 14.0), Vector2(6.5, 14.0),
	Vector2(-6.5, 21.0), Vector2(6.5, 21.0)]
const HEAP_AHEAD_M := 11.0
const HEAP_R := 6.4
const HEAP_TOP_R := 0.6
const HEAP_SIDES := 18
const HEAP_H := 3.25
# The poured heap from its foot to its top, [radius, height]. Each stretch is a little steeper than the one below it,
# so a rolling ball is led up the heap. The first one runs on under the ground, for the bins that stand where it falls away.
# tools/blender/world_two/pit_ore_bin.py draws the same profile.
const HEAP_CONES := [Vector2(17.0, -0.96), Vector2(10.3, -0.09), Vector2(7.0, 0.338), Vector2(5.9, 0.624), Vector2(4.9, 1.014), Vector2(HEAP_TOP_R, HEAP_H)]
const POUR_S := 1.2
const BROW_FALL_S := 0.5
const BROW_POSTS := 8
const BROW_POST_Z := 1.75
# Open enough to pour, low enough that the chase camera passes over it.
const GATE_OPEN_DEG := 60.0
const BIN_LEGS := [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]
# The fallen wedge's side profile as [z, y], matching pit_shored_brow_fallen.glb.
const WEDGE := [Vector2(-2.6, 0.0), Vector2(5.8, 0.0), Vector2(5.4, 0.18), Vector2(1.8, 1.85),
	Vector2(-1.4, 3.35), Vector2(-2.6, 3.55)]
const CART_SIZE := Vector3(3.0, 2.4, 4.0)
const CART_LIP_REACH_M := 14.0
const CART_LIP_DROP_M := 2.0
const CART_MAX_SPEED := 48.0
const CART_MAX_LOFT := 6.0
# A rail cart from behind the start draws level with a ball rolling down the dump about halfway.
const RAIL_FROM_MPS := 24.0
const RAIL_ACCEL := 2.5
const RAIL_TOP_MPS := 36.0
const RAIL_REACH_M := 2.5
const RAIL_ORE_EVERY_S := 0.12
const RAIL_START_M := -8.0
# From the middle of the track to the lever of its switch.
const LEVER_ASIDE_M := 3.3
# Every load and every broken thing shares one small pool of dust clouds. A cart too far off to be watched takes none, and
# the carts together leave half of the pool to what the ball hits.
const RAIL_DUST_REACH_M := 150.0
const RAIL_DUST_MOST := 7
const LOG_R := 0.275
const LOG_LEN := 3.6
const LOG_SEATS := [Vector2(-0.58, 0.575), Vector2(0.0, 0.575), Vector2(0.58, 0.575), Vector2(-0.29, 1.05), Vector2(0.29, 1.05)]
const LOG_DT := 1.0 / 60.0
const LOG_STEPS := 480
const LOG_DRAG := 2.0
const LOG_KICK_SPEED := 6.0
const LOG_KICK_GAP_S := 0.6
# A roof slab: a piece of cave roof held up by timbers it shares with the rest of its group.
const ROOF_H := 18.0
const BEAM_COLOUR := Color(0.33, 0.22, 0.13)
const POST_HP := 40.0
const TOPPLE_S := 0.9
const SLAB_HALF := Vector2(7.2, 5.2)
## Each piece of the broken slab lies flush on the ground as it is, a tenth of a metre high at its middle.
const CHUNK_FLAT := 0.05
const CHUNK_SPREAD_M := 1.8
const CHUNK_LEAN_M := 1.8
const CHUNK_SINK_M := 0.06
const LAID_RINGS := 10
const LAID_SIDES := 24
const LAID_UNDER := -0.1
const LAID_SLOPE := 0.08
const CHUNK_BREAK_S := 0.35
## Speed added to a ball under a landing slab, along its own line. Nothing is ever taken from it.
const ROOF_PUSH := 9.0
# A shoring set: two posts and a cap across a drift. Either post brings the lot down into a low
# heap that a ball rolls over.
const SET_HALF_W := 4.1
const SET_POST_X := 3.6
const SET_TALL := 6.8
const SET_FALL_S := 0.45
const HEAP_DEPTH := 2.0
# That heap from its crest outward: as flat as a ball rolls over with its speed, the same all round, and running on under the
# ground, because a drift's floor is not level. tools/blender/world_two/sink_shoring_set.py draws the same shape.
const LOW_CREST_M := 2.0
const LOW_HIGH := 0.45
const LOW_ROUND_M := 1.0
const LOW_SLOPE := 0.11
const LOW_UNDER := -0.6
const LOW_TURN := 5
const SET_NET_M := 0.5

signal fell(id: String, opens: String)


class Load extends RefCounted:
	var id := ""
	var kind := ""
	var row := {}
	var origin := Vector3.ZERO
	var basis := Basis.IDENTITY
	var parts: Array[String] = []
	var needs := 1
	var broken := 0
	var state := "held"
	var t := 0.0
	var root: Node3D = null
	var whole: Node3D = null
	var after: Node3D = null
	var solids: Array = []
	var marks: Array = []
	var data := {}

	func fwd() -> Vector3:
		return basis.z

	func world(local: Vector3) -> Vector3:
		return origin + basis * local

	func local(point: Vector3) -> Vector3:
		return basis.inverse() * (point - origin)


class RollingLog extends RefCounted:
	var node: Node3D = null
	var path := PackedVector3Array()
	var run := PackedFloat32Array()
	var t := 0.0
	var delay := 0.0
	var seat := Vector2.ZERO
	var facing := Basis.IDENTITY
	var rolled := 0.0
	var moving := false
	var struck := {}
	var kicked_at := -10.0


var _ctx := {}
var _loads: Array[Load] = []
var _by_part := {}
## The middle lines of the rails laid so far, seen from above.
var _tracks: Array[PackedVector2Array] = []
var _broken := {}
var _clock := 0.0
# Who lives in this step, once somebody has asked.
var _living_now: Array = []
var _share_living := false
var _scenes := {}
var _marks: GuideMarks = null
var _beam_material: StandardMaterial3D
var _lamps := 0


## ctx: height, pieces, player, gravity and, when present, ground (the guide rings sit on it), combat,
## flatten, home_at, sfx, shake, draw and, for a roof, sky_open(parent, index, foot, height) and sky_close.
## `broken` keeps the part ids already knocked out in this stage and is written to as more fall.
func build(fall_rows: Array, ctx: Dictionary, broken: Dictionary) -> void:
	teardown()
	_ctx = ctx
	_broken = broken
	if bool(ctx.get("draw", true)) and ctx.has("ground"):
		_marks = GuideMarks.new()
		add_child(_marks)
		_marks.setup(ctx.ground, SURFACE_WORLD)
	for row: Dictionary in fall_rows:
		_loads.append(_make(row))
	for l in _loads:
		_restore(l)
	# A load can land between the camera and the pilot: it opens a window there instead of hiding them.
	HordeCover.register_hull(self)


func step(delta: float) -> void:
	_clock += delta
	_share_living = true
	_living_now = []
	for l in _loads:
		if l.state == "held" and l.row.has("leaves_s") and _clock >= float(l.row.leaves_s):
			_leave(l)
		match l.state:
			"warn":
				l.t += delta
				_shudder(l)
				if l.t >= float(WARN_S[l.kind]):
					l.t -= float(WARN_S[l.kind])
					_release(l)
			"falling":
				l.t += delta
				_advance(l)
		if l.kind == "log_rick" and l.data.has("logs"):
			_step_logs(l, delta)
		elif l.kind == "roof_slab":
			_step_roof(l, delta)
		if l.state == "down" and not (l.data.get("late", []) as Array).is_empty():
			_harden(l)
	_share_living = false
	if _marks != null and _ctx.has("player"):
		_marks.update(_ball(), get_viewport().get_camera_3d() if is_inside_tree() else null, delta)


func ids() -> Array[String]:
	var out: Array[String] = []
	for l in _loads:
		out.append(l.id)
	return out


func state_of(id: String) -> String:
	var l := _load(id)
	return l.state if l != null else ""


func parts_of(id: String) -> Array[String]:
	var l := _load(id)
	var out: Array[String] = []
	if l != null:
		out.assign(l.parts)
	return out


func needs_of(id: String) -> int:
	var l := _load(id)
	return l.needs if l != null else 0


## Where the load ends up: the cart's landing, the heap's middle, the deck's foot.
func rest_of(id: String) -> Vector3:
	var l := _load(id)
	return l.data.get("rest", l.origin) if l != null else Vector3.INF


func logs_of(id: String) -> Array[Vector3]:
	var l := _load(id)
	var out: Array[Vector3] = []
	if l != null and l.data.has("logs"):
		for stick: RollingLog in l.data.logs:
			out.append(stick.node.global_position)
	return out


func teardown() -> void:
	var sky_close: Callable = _ctx.get("sky_close", Callable())
	if sky_close.is_valid():
		sky_close.call()
	_lamps = 0
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_loads.clear()
	_by_part.clear()
	_tracks.clear()
	_marks = null
	_clock = 0.0


func _load(id: String) -> Load:
	for l in _loads:
		if l.id == id:
			return l
	return null


func _make(row: Dictionary) -> Load:
	var l := Load.new()
	l.id = String(row.id)
	l.kind = String(row.kind)
	l.row = row
	var at := Vector2(float(row.at[0]), float(row.at[1]))
	l.basis = Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0))))
	l.origin = Vector3(at.x, _height(Vector3(at.x, 0.0, at.y)), at.y)
	l.root = Node3D.new()
	l.root.name = "Load_" + l.id
	add_child(l.root)
	match l.kind:
		"ore_cart":
			_make_cart(l)
		"rail_cart":
			# A track with a bend leaves its mouth on one line and runs the rest of the way on the row's yaw. With a
			# switch it forks from an earlier row's track at the bend and is clear of it at the switch's far end.
			l.data.onward = Vector2(l.basis.z.x, l.basis.z.z)
			var bends := PackedVector2Array()
			for key: String in ["via", "switch"]:
				if row.has(key):
					bends.append(Vector2(float(row[key][0]), float(row[key][1])))
			l.data.bends = bends
			if row.has("via"):
				var out := Vector3(bends[0].x, l.origin.y, bends[0].y) - l.origin
				l.basis = Basis(Vector3.UP, atan2(out.x, out.z))
			_make_cart(l)
			_lay_rails(l)
		"drop_deck":
			_make_deck(l)
		"ore_bin":
			_make_bin(l)
		"shored_brow":
			_make_brow(l)
		"log_rick":
			_make_rick(l)
		"roof_slab":
			_make_roof(l)
		"shoring_set":
			_make_set(l)
	l.needs = int(row.get("needs", 2)) if l.kind == "roof_slab" else mini(int(row.get("needs", l.needs)), l.parts.size())
	return l


# --- what each load is made of ---

func _make_cart(l: Load) -> void:
	var cart := _model("pit_ore_cart", l.origin, l.basis, l.root)
	l.whole = cart
	# On rails it leaves at the ball's first touch, however slow, and holds up nothing that rolls.
	var on_rails := l.kind == "rail_cart"
	# Whichever part the ball meets first pays: the others go with it and pay nothing.
	var give := {"scrap_reward": int(l.row.get("scrap_reward", 0))}
	if on_rails:
		give["passable"] = true
	for side in [-1.0, 1.0]:
		var chock := _model("pit_ore_chock", l.world(Vector3(side * 1.1, 0.0, 2.35)), l.basis, l.root)
		l.data["chock%d" % int(side)] = chock
		_part(l, "chock%d" % int(side), Vector3(side * 1.1, 0.25, 2.35), Vector3(0.6, 0.5, 0.9), 0.0 if on_rails else 10.0, give)
	_part(l, "cart", Vector3(0.0, CART_SIZE.y * 0.5, 0.0), CART_SIZE, 0.0 if on_rails else 40.0, give)
	_ctx.pieces.share_pay(l.parts)


func _lay_rails(l: Load) -> void:
	var forks: bool = l.row.has("switch")
	var line := MineTrack.lay(l.root, func(along: float) -> Transform3D: return Transform3D(_track_facing(l, along), _on_track(l, along)),
		RAIL_START_M, float(l.row.roll_m), l.id.hash(), _tracks, forks)
	_tracks.append(line)
	if not forks:
		return
	var bends: PackedVector2Array = l.data.bends
	var fork := bends[0]
	for other in _loads:
		if other.kind == "rail_cart":
			MineTrack.share(other.root, line, fork, bends[1])
	var out := signf((bends[1] - fork).dot(Vector2(l.basis.x.x, l.basis.x.z)))
	var beside := Vector3(fork.x, 0.0, fork.y) + l.basis.x * out * LEVER_ASIDE_M
	beside.y = _height(beside)
	MineTrack.stand(l.root, Transform3D(l.basis * Basis(Vector3.UP, 0.0 if out > 0.0 else PI), beside))


func _on_track(l: Load, along: float) -> Vector3:
	var seen := MineTrack.way(Vector2(l.origin.x, l.origin.z), l.data.bends, l.data.onward, along, MineTrack.SWITCH_EASE_M if l.row.has("switch") else 0.0)
	var at := Vector3(seen.x, 0.0, seen.y)
	at.y = _height(at)
	return at


func _track_facing(l: Load, along: float) -> Basis:
	return Basis.looking_at(_on_track(l, along) - _on_track(l, along + 2.0), Vector3.UP)


func _make_deck(l: Load) -> void:
	# The hinge sits on the cliff top; the ground at the origin itself may already be below it.
	l.origin.y = float(l.row.get("y", _height(l.world(Vector3(0.0, 0.0, -2.0)))))
	var body := AnimatableBody3D.new()
	body.name = "DeckBody"
	body.sync_to_physics = false
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(_box_shape(DECK_SIZE, Vector3(0.0, -DECK_SIZE.y * 0.5, DECK_SIZE.z * 0.5)))
	l.root.add_child(body)
	body.transform = Transform3D(l.basis, l.origin)
	_model("pit_drop_deck", Vector3.ZERO, Basis.IDENTITY, body)
	l.data.body = body
	l.data.tilt = float(l.row.get("tilt_deg", _tilt_to_ground(l)))
	l.data.rest = l.world(Vector3(0.0, 0.0, DECK_SIZE.z * cos(deg_to_rad(l.data.tilt))))
	var props := {}
	for i in PROP_SPOTS.size():
		var spot: Vector2 = PROP_SPOTS[i]
		var foot := l.world(Vector3(spot.x, 0.0, spot.y))
		foot.y = _height(foot)
		var tall := l.origin.y - DECK_SIZE.y - foot.y
		if tall < 1.2:
			continue
		var part := "prop%d" % i
		var prop := _model("pit_deck_prop", foot, l.basis, l.root)
		prop.scale = Vector3(1.0, tall / PROP_M, 1.0)
		var stump := _model("pit_deck_prop_snapped", foot, l.basis, l.root)
		stump.scale = Vector3(1.0, minf(1.0, tall / PROP_M), 1.0)
		stump.visible = false
		props[part] = [prop, stump]
		_part(l, part, l.local(foot + Vector3.UP * tall * 0.5), Vector3(0.8, tall, 0.8), 30.0)
	l.data.props = props
	l.needs = l.parts.size()
	# A slam on the planks does the work of all the props. Rolling over them does nothing.
	_part(l, "planks", Vector3(0.0, -DECK_SIZE.y * 0.5, DECK_SIZE.z * 0.5), DECK_SIZE, 1.0,
		{"only_by": "slam", "solid": false})
	_mark(l, "top", l.world(Vector3(0.0, 0.0, -5.0)))
	_mark(l, "foot", l.data.rest + l.fwd() * 5.0)


func _tilt_to_ground(l: Load) -> float:
	var deg := DECK_TILT_DEG.x
	while deg < DECK_TILT_DEG.y:
		var a := deg_to_rad(deg)
		var tip := l.world(Vector3(0.0, -sin(a) * DECK_SIZE.z, cos(a) * DECK_SIZE.z))
		if tip.y <= _height(tip) + 0.2:
			break
		deg += 0.5
	return deg


func _make_bin(l: Load) -> void:
	l.whole = _model("pit_ore_bin", l.origin, l.basis, l.root)
	l.after = _model("pit_ore_bin_empty", l.origin, l.basis, l.root)
	l.after.visible = false
	_solid(l, Vector3(0.0, 9.5, 0.0), Vector3(9.4, 8.3, 9.4))
	l.data.legs = [_cut(l.whole, BIN_LEGS.size(), _leg_of), _cut(l.after, BIN_LEGS.size(), _leg_of)]
	for leg: Vector2i in BIN_LEGS:
		_part(l, "leg%d_%d" % [leg.x, leg.y], Vector3(3.85 * leg.x, 2.55, 3.85 * leg.y), Vector3(0.95, 5.1, 0.95), 40.0)
	_part(l, "gate", Vector3(0.0, 3.4, 3.99), Vector3(3.4, 1.95, 0.4), 30.0)
	var centre := l.world(Vector3(0.0, 0.0, HEAP_AHEAD_M))
	centre.y = _height(centre)
	l.data.rest = centre
	var heap := _model("pit_ore_heap", centre, l.basis, l.root)
	heap.visible = false
	l.data.heap = heap
	var mouth := l.world(Vector3(0.0, 0.0, 5.0))
	mouth.y = _height(mouth)
	var stream := _model("pit_ore_stream", mouth, l.basis, l.root)
	stream.scale = Vector3(1.0, (l.origin.y + 4.3 - mouth.y) / 5.35, 1.0)
	stream.visible = false
	l.data.stream = stream
	var heap_body: StaticBody3D = null
	for k in HEAP_CONES.size() - 1:
		var cone := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for i in HEAP_SIDES:
			var a := TAU * float(i) / HEAP_SIDES
			for edge: Vector2 in [HEAP_CONES[k], HEAP_CONES[k + 1]]:
				points.append(Vector3(cos(a) * edge.x, edge.y, sin(a) * edge.x))
		cone.points = points
		if heap_body == null:
			heap_body = _body(l, cone, Transform3D(l.basis, centre), false)
		else:
			var holder := CollisionShape3D.new()
			holder.shape = cone
			heap_body.add_child(holder)
	l.data.heap_body = heap_body
	_mark(l, "foot", centre + l.fwd() * (HEAP_R + 4.0))


func _make_brow(l: Load) -> void:
	l.origin.y = _height(l.world(Vector3(0.0, 0.0, 2.0)))
	l.whole = _model("pit_shored_brow", l.origin, l.basis, l.root)
	l.data.posts = _cut(l.whole, BROW_POSTS, _post_of)
	l.after = _model("pit_shored_brow_fallen", l.origin, l.basis, l.root)
	l.after.visible = false
	l.data.wall = [_solid(l, Vector3(0.0, 2.55, -1.35), Vector3(19.6, 5.1, 2.2)),
		_solid(l, Vector3(0.0, 6.32, 0.0), Vector3(20.0, 3.25, 4.95))]
	l.data.cap = _camera_block(l, Vector3(0.0, 6.32, 0.0), Vector3(20.0, 3.25, 4.95))
	for i in BROW_POSTS:
		_part(l, "post%d" % i, Vector3(_post_x(i), 2.4, BROW_POST_Z), Vector3(0.6, 4.8, 0.6), 30.0)
	l.needs = 4
	var wedge := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for x in [-9.8, 9.8]:
		for p: Vector2 in WEDGE:
			points.append(Vector3(x, p.y, p.x))
	wedge.points = points
	l.data.wedge_body = _body(l, wedge, Transform3D(l.basis, l.origin), false)
	l.data.rest = l.world(Vector3(0.0, 0.0, 0.0))
	_mark(l, "foot", l.world(Vector3(0.0, 0.0, 9.0)))


static func _post_x(i: int) -> float:
	return -8.4 + 2.4 * i


# The brow and the bin are one mesh each. The pieces the ball can knock away are cut out of it:
# `slot_of` takes a triangle's middle and names the piece it belongs to, or -1 for what stays.
static func _cut(model: Node3D, pieces: int, slot_of: Callable) -> Array:
	var nodes: Array = []
	var source := model.find_child("Base", true, false) as MeshInstance3D
	if source == null:
		return nodes
	var meshes: Array = []
	for i in pieces + 1:
		meshes.append(ArrayMesh.new())
	for s in source.mesh.get_surface_count():
		var arrays: Array = source.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var sorted: Array = []
		for i in pieces + 1:
			sorted.append(PackedInt32Array())
		for k in range(0, index.size(), 3):
			var found: int = slot_of.call((verts[index[k]] + verts[index[k + 1]] + verts[index[k + 2]]) / 3.0)
			var slot := pieces if found < 0 else found
			var list: PackedInt32Array = sorted[slot]
			list.append_array(PackedInt32Array([index[k], index[k + 1], index[k + 2]]))
			sorted[slot] = list
		for slot in pieces + 1:
			if (sorted[slot] as PackedInt32Array).is_empty():
				continue
			var mesh: ArrayMesh = meshes[slot]
			var piece := arrays.duplicate()
			piece[Mesh.ARRAY_INDEX] = sorted[slot]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece)
			mesh.surface_set_material(mesh.get_surface_count() - 1, source.get_active_material(s))
	# The new meshes carry their materials; an override left on the old surface order would
	# land on the wrong surface once one has been cut away whole.
	for s in source.get_surface_override_material_count():
		source.set_surface_override_material(s, null)
	source.mesh = meshes[pieces]
	for i in pieces:
		var node := MeshInstance3D.new()
		node.name = "Cut%d" % i
		node.mesh = meshes[i]
		source.add_child(node)
		nodes.append(node)
	return nodes


static func _post_of(mid: Vector3) -> int:
	# The sill and the cap beam run the whole width and stay.
	if absf(mid.z - BROW_POST_Z) >= 0.4 or mid.y <= 0.37 or mid.y >= 4.5:
		return -1
	var i := roundi((mid.x + 8.4) / 2.4)
	return i if i >= 0 and i < BROW_POSTS and absf(mid.x - _post_x(i)) < 0.4 else -1


# The four corner legs, in BIN_LEGS order. The beams over them stay.
static func _leg_of(mid: Vector3) -> int:
	if absf(mid.x) < 3.3 or absf(mid.z) < 3.3 or mid.y >= 4.9:
		return -1
	return BIN_LEGS.find(Vector2i(signi(int(mid.x * 10.0)), signi(int(mid.z * 10.0))))


# Only the camera meets this: it keeps the view out of what is drawn and has no other solid.
func _camera_block(l: Load, centre: Vector3, size: Vector3) -> AnimatableBody3D:
	var body := ChaseCamera.camera_body()
	body.add_child(_box_shape(size, Vector3.ZERO))
	l.root.add_child(body)
	body.transform = Transform3D(l.basis, l.world(centre))
	return body


func _make_rick(l: Load) -> void:
	l.whole = _model("pit_log_rick", l.origin, l.basis, l.root)
	l.after = _model("pit_log_rick_broken", l.origin, l.basis, l.root)
	l.after.visible = false
	_part(l, "rick", Vector3(0.0, 1.2, 0.0), Vector3(3.6, 2.4, 3.5), 40.0)
	l.data.rest = l.origin


# --- building blocks ---

func _part(l: Load, part: String, centre: Vector3, size: Vector3, hp: float, extra := {}) -> void:
	var part_id := "fall_%s_%s" % [l.id, part]
	# The planks are a second way to the same end, not one more prop to knock out.
	if part == "planks":
		l.data.planks = part_id
	else:
		l.parts.append(part_id)
	_by_part[part_id] = l
	var row := {"id": part_id, "tier": 3, "at": l.world(centre), "size": size,
		"yaw_deg": rad_to_deg(l.basis.get_euler().y), "hp": hp, "scrap_reward": 0, "family": "timber",
		"dust_kind": DUST[l.kind], "drawn": false,
		"on_break": func(id: String, at: Vector3) -> void: _knocked(id, at)}
	row.merge(extra, true)
	_ctx.pieces.add_piece(row)


func _solid(l: Load, centre: Vector3, size: Vector3) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return _body(l, shape, Transform3D(l.basis, l.world(centre)), true)


func _body(l: Load, shape: Shape3D, at: Transform3D, on: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1 if on else 0
	body.collision_mask = 0
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	l.root.add_child(body)
	body.transform = at
	l.solids.append(body)
	return body


static func _box_shape(size: Vector3, at: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = at
	return holder


func _model(model: String, at: Vector3, facing: Basis, parent: Node) -> Node3D:
	var path := LOG_MODEL if model == "log" else MODELS % model
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var node: Node3D = (_scenes[path] as PackedScene).instantiate()
	if bool(_ctx.get("draw", true)):
		EnemyCampBodies.dress(node, SURFACE_WORLD)
		# The brow is the cliff's own rock. Its models paint it dark for a lamp-lit cave, which reads
		# as flat black slabs beside the face in daylight, so it takes the mine's rock instead.
		if model.begins_with("pit_shored_brow"):
			EnemyCampBodies.dress_rock(node, "world_rock" if model == "pit_shored_brow" else "world_rock_loose")
		# A piece of cave roof is the stone of that roof. The models' own basalt is a blue grey, which nothing else there has.
		elif model.begins_with("sink_roof"):
			EnemyCampBodies.dress_rock(node, "plain_rock")
	parent.add_child(node)
	node.transform = Transform3D(facing, at)
	NearLens.stand(node)
	return node


func _mark(l: Load, label: String, at: Vector3) -> void:
	if _marks == null:
		return
	var mark := _marks.landing("%s_%s" % [l.id, label], Vector3(at.x, _height(at), at.z), 3.8, SURFACE_WORLD)
	mark.visible = false
	_marks.add_child(mark)
	l.marks.append(mark)


func _height(at: Vector3) -> float:
	return float(_ctx.height.call(at.x, at.z))


func _ball() -> Vector3:
	var player: Variant = _ctx.get("player")
	return player.shown_position() if is_instance_valid(player) else Vector3.INF


func _sound(id: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	var sfx: Callable = _ctx.get("sfx", Callable())
	if sfx.is_valid():
		sfx.call(id, at, db, pitch)


func _dust(at: Vector3, half: Vector3, kind: String, dir: Vector3, speed := 10.0) -> void:
	if _ctx.has("pieces") and is_instance_valid(_ctx.pieces):
		_ctx.pieces.raise_dust(at, half, kind, dir, speed)


func _cart_dust(at: Vector3, half: Vector3, kind: String, dir: Vector3, speed: float, most := RAIL_DUST_MOST) -> void:
	if not (_ctx.has("pieces") and is_instance_valid(_ctx.pieces)) or _ball().distance_to(at) >= RAIL_DUST_REACH_M:
		return
	var free := RAIL_DUST_MOST - int(_ctx.pieces.live_dust_clouds())
	_ctx.pieces.raise_dust(at, half, kind, dir, speed, mini(most, free))


# --- knocked out, warned, falling ---

# Nobody has to touch it: the mine is still working, and the cart goes when its time comes.
func _leave(l: Load) -> void:
	for part_id in l.parts:
		_broken[part_id] = true
	l.broken = l.needs
	_trigger(l)


func _knocked(part_id: String, at: Vector3) -> void:
	var l: Load = _by_part.get(part_id)
	if l == null:
		return
	_broken[part_id] = true
	_show_broken(l, part_id)
	_sound("prop_crew_strain", at, 2.0)
	if l.kind == "roof_slab":
		_weaken_roof(l)
		return
	if l.state != "held":
		return
	l.broken += 1
	if part_id == l.data.get("planks", ""):
		l.broken = l.needs
	if l.broken < l.needs:
		_dust(l.world(Vector3(0.0, 6.0, 2.0)), Vector3(4.0, 0.5, 2.0), DUST[l.kind], Vector3.DOWN, 2.0)
		if l.kind == "drop_deck":
			_pose_deck(l, DECK_SAG_DEG * float(l.broken) / float(l.needs) * 0.6)
		return
	_trigger(l)


func _show_broken(l: Load, part_id: String) -> void:
	var part := part_id.trim_prefix("fall_%s_" % l.id)
	if l.data.has("timbers"):
		_topple(l, part)
	elif l.data.has("props") and l.data.props.has(part):
		l.data.props[part][0].visible = false
		l.data.props[part][1].visible = true
	elif l.data.has("legs") and part.begins_with("leg"):
		var sides := part.trim_prefix("leg").split("_")
		var leg := BIN_LEGS.find(Vector2i(int(sides[0]), int(sides[1])))
		for model: Array in l.data.legs:
			if leg >= 0 and leg < model.size():
				(model[leg] as Node3D).visible = false
	# A shoring set comes down whole, so its posts are not drawn one by one.
	elif part.begins_with("post") and l.data.has("posts"):
		var i := int(part.trim_prefix("post"))
		if i < (l.data.posts as Array).size():
			(l.data.posts[i] as Node3D).visible = false


func _trigger(l: Load) -> void:
	l.state = "warn"
	l.t = 0.0
	var player: Variant = _ctx.get("player")
	l.data.ball_velocity = player.state.velocity if is_instance_valid(player) else Vector3.ZERO
	# Whatever still holds the load goes with it, so nothing solid is left where it was.
	_let_go(l)
	_sound("cave_in_rumble", l.origin, 4.0)
	_sound("prop_crew_strain", l.origin, 5.0, 0.8)
	match l.kind:
		"ore_cart", "rail_cart":
			_sound("chain_crash", l.origin, 6.0, 1.2)
			var chocks := l.world(Vector3(0.0, 0.6, 2.0))
			if l.kind == "rail_cart":
				_cart_dust(chocks, Vector3(1.5, 0.4, 1.0), "timber", l.fwd(), 6.0)
			else:
				_dust(chocks, Vector3(1.5, 0.4, 1.0), "timber", l.fwd(), 6.0)
			_release(l)
		"drop_deck":
			_dust(l.world(Vector3(0.0, 0.0, 12.0)), Vector3(7.0, 0.5, 10.0), "timber", Vector3.DOWN, 2.0)
		"ore_bin":
			_dust(l.world(Vector3(0.0, 3.6, 4.6)), Vector3(1.6, 0.5, 0.6), "rock", l.fwd(), 6.0)
		"shored_brow":
			_dust(l.world(Vector3(0.0, 4.6, 2.0)), Vector3(9.0, 0.4, 1.0), "rock", Vector3.DOWN, 2.0)
		"log_rick":
			_dust(l.world(Vector3(0.0, 1.0, 0.0)), Vector3(1.8, 0.6, 1.8), "timber", l.fwd(), 6.0)
		"shoring_set":
			_dust(l.world(Vector3(0.0, SET_TALL, 0.0)), Vector3(SET_HALF_W, 0.4, 0.6), "timber", Vector3.DOWN, 4.0)
		"roof_slab":
			# Grit pours from the seams and off the timbers for the half second before it goes.
			for x in [-5.0, 0.0, 5.0]:
				_dust(l.world(Vector3(x, float(l.data.top) - 1.0, 0.0)), Vector3(1.6, 0.6, 3.0), "rock", Vector3.DOWN, 9.0)


func _let_go(l: Load) -> void:
	# The other timbers of a roof still stand and still hold the rest of it.
	if l.kind == "roof_slab":
		return
	var pieces: Node = _ctx.pieces
	for part_id in l.parts:
		# The bin keeps standing on the legs the ball did not take.
		if l.kind == "ore_bin" and part_id.contains("_leg"):
			continue
		pieces.settle_broken(part_id)
		_show_broken(l, part_id)
	if l.data.has("planks"):
		pieces.settle_broken(l.data.planks)


func _shudder(l: Load) -> void:
	var calm := 0.35 if MotionPrefs.reduced_motion else 1.0
	var shake := sin(l.t * 55.0) * 0.07 * calm
	match l.kind:
		"drop_deck":
			_pose_deck(l, lerpf(0.0, DECK_SAG_DEG, l.t / float(WARN_S[l.kind])) + shake * 3.0)
		"ore_bin", "shored_brow", "log_rick":
			l.whole.position = l.origin + l.basis.x * shake
		"roof_slab":
			l.whole.position = l.origin + Vector3.UP * float(l.data.top) + l.basis.x * shake * 2.0
		"shoring_set":
			l.whole.position = l.origin + l.basis.x * shake
		_:
			pass
	if l.kind == "ore_bin":
		var gate := l.whole.find_child("Gate", true, false) as Node3D
		if gate != null:
			gate.rotation.x = -deg_to_rad(GATE_OPEN_DEG) * clampf(l.t / float(WARN_S[l.kind]), 0.0, 1.0)


# The warning is over: the load starts to move.
func _release(l: Load) -> void:
	l.state = "falling"
	match l.kind:
		"ore_cart":
			_plan_cart(l)
		"rail_cart":
			_plan_rail(l)
		"ore_bin":
			l.data.stream.visible = true
			l.data.heap.visible = true
			_sound("cave_in_rumble", l.origin, 6.0, 1.15)
		"log_rick":
			l.whole.visible = false
			l.after.visible = true
			_start_logs(l)
	_advance(l)


func _advance(l: Load) -> void:
	match l.kind:
		"ore_cart":
			_fly_cart(l)
		"rail_cart":
			_run_cart(l)
		"drop_deck":
			var u := clampf(l.t / DECK_FALL_S, 0.0, 1.0)
			_pose_deck(l, lerpf(DECK_SAG_DEG, l.data.tilt, u * u))
			if u >= 1.0:
				_land(l)
		"ore_bin":
			var u := clampf(l.t / POUR_S, 0.0, 1.0)
			var grow := 1.0 - (1.0 - u) * (1.0 - u)
			l.data.heap.scale = Vector3(lerpf(0.15, 1.0, grow), lerpf(0.05, 1.0, u), lerpf(0.15, 1.0, grow))
			if int(l.t * 8.0) != int((l.t - 1.0 / 60.0) * 8.0):
				_dust(l.data.rest + Vector3.UP, Vector3(3.0 * grow, 0.5, 3.0 * grow), "rock", l.fwd(), 4.0)
			if u >= 1.0:
				_land(l)
		"shored_brow":
			var u := clampf(l.t / BROW_FALL_S, 0.0, 1.0)
			l.whole.transform = Transform3D(l.basis * Basis(Vector3.RIGHT, 0.12 * u * u), l.origin + Vector3.DOWN * 4.6 * u * u)
			(l.data.cap as AnimatableBody3D).transform = l.whole.transform.translated_local(Vector3(0.0, 6.32, 0.0))
			if u >= 1.0:
				_land(l)
		"log_rick":
			_land(l)
		"shoring_set":
			var u := clampf(l.t / SET_FALL_S, 0.0, 1.0)
			l.whole.transform = Transform3D(l.basis * Basis(Vector3.RIGHT, 0.5 * u * u), l.origin + Vector3.DOWN * 3.5 * u * u)
			if u >= 1.0:
				_land(l)
		"roof_slab":
			var y := float(l.data.top) - 0.5 * float(_ctx.gravity) * l.t * l.t
			l.whole.position = l.origin + Vector3.UP * maxf(0.0, y)
			if y <= 0.0:
				_land(l)


func _pose_deck(l: Load, deg: float) -> void:
	var body: AnimatableBody3D = l.data.body
	var a := deg_to_rad(deg)
	body.transform = Transform3D(l.basis * Basis(Vector3.RIGHT, a), l.origin)
	# Planks coming down on a ball below them would pin it, so they only carry a ball that is on top.
	var ball := _ball()
	if ball != Vector3.INF:
		var p := l.local(ball)
		var under := absf(p.x) < DECK_SIZE.x * 0.5 + BALL_R and p.z > 0.0 and p.z < DECK_SIZE.z \
			and p.y < -p.z * tan(a) - DECK_SIZE.y * 0.5
		body.collision_layer = 0 if under else 1


func _plan_cart(l: Load) -> void:
	var fwd := l.fwd()
	var lip := 4.0
	var d := 1.0
	while d <= CART_LIP_REACH_M:
		if _height(l.origin + fwd * d) < l.origin.y - CART_LIP_DROP_M:
			lip = maxf(1.0, d - 1.0)
			break
		d += 1.0
	var from := l.origin + fwd * lip
	from.y = _height(from)
	var to := l.origin + fwd * (lip + 30.0)
	var home_at: Callable = _ctx.get("home_at", Callable())
	var home: Variant = home_at.call(String(l.row.get("falls_on", ""))) if home_at.is_valid() and l.row.has("falls_on") else null
	if l.row.has("lands"):
		to = Vector3(float(l.row.lands[0]), 0.0, float(l.row.lands[1]))
	elif home is Vector2:
		to = Vector3(home.x, 0.0, home.y)
	to.y = _height(to)
	var g := float(_ctx.gravity)
	var span := maxf(8.0, Vector2(to.x - from.x, to.z - from.z).length())
	var drop := maxf(0.0, from.y - to.y)
	# The longest flight that needs no more than a small hop off the lip.
	var longest := (CART_MAX_LOFT + sqrt(CART_MAX_LOFT * CART_MAX_LOFT + 2.0 * g * drop)) / g
	var v: Vector3 = l.data.get("ball_velocity", Vector3.ZERO)
	var behind := maxf(0.0, v.dot(fwd))
	var speed := minf(CART_MAX_SPEED, maxf(span / longest, behind * 1.15))
	var start_speed := clampf(behind * 1.1, 8.0, speed)
	var roll_s := 2.0 * lip / (start_speed + speed)
	var fly_s := span / speed
	l.data.plan = {"from": from, "to": to, "v0": start_speed, "v": speed, "roll_s": roll_s, "fly_s": fly_s,
		"vy": (to.y - from.y + 0.5 * g * fly_s * fly_s) / fly_s}
	l.data.rest = to
	l.data.chock_from = [l.data["chock-1"].position, l.data["chock1"].position]
	_sound("prop_crew_collapse", l.origin, 2.0, 1.3)


func _fly_cart(l: Load) -> void:
	var plan: Dictionary = l.data.plan
	var fwd := l.fwd()
	var side := l.basis.x
	var at: Vector3
	var pitch := 0.0
	var t := l.t
	if t < plan.roll_s:
		var accel: float = (plan.v - plan.v0) / plan.roll_s
		var along: float = plan.v0 * t + 0.5 * accel * t * t
		at = l.origin + fwd * along
		at.y = _height(at)
	else:
		var f := minf(t - plan.roll_s, plan.fly_s)
		var u: float = f / plan.fly_s
		var flat: Vector3 = (plan.from as Vector3).lerp(plan.to, u)
		at = Vector3(flat.x, plan.from.y + plan.vy * f - 0.5 * float(_ctx.gravity) * f * f, flat.z)
		pitch = u * u * PI * 0.55
	var facing := l.basis * Basis(Vector3.RIGHT, pitch)
	l.whole.transform = Transform3D(facing, at + Vector3.UP * 1.2 - facing * Vector3(0.0, 1.2, 0.0))
	_kick_chocks(l, t)
	if t >= plan.roll_s + plan.fly_s:
		_land(l)


# The chocks are kicked out sideways as the wheels climb them.
func _kick_chocks(l: Load, t: float) -> void:
	var kick := minf(t, 0.6)
	for i in 2:
		var way := -1.0 if i == 0 else 1.0
		var chock: Node3D = l.data["chock%d" % int(way)]
		chock.position = l.data.chock_from[i] + l.basis.x * way * 5.0 * kick + Vector3.UP * (4.0 * kick - 8.0 * kick * kick)
		chock.rotation.z = way * kick * 9.0


func _plan_rail(l: Load) -> void:
	var v: Vector3 = l.data.get("ball_velocity", Vector3.ZERO)
	l.data.from_mps = clampf(v.dot(l.fwd()) + 3.0, RAIL_FROM_MPS, RAIL_TOP_MPS)
	l.data.hit = {}
	l.data.puff = 0
	l.data.rest = _on_track(l, float(l.row.roll_m))
	l.data.chock_from = [l.data["chock-1"].position, l.data["chock1"].position]


# It has no solid: it passes through a ball and through what it hits, so it never takes speed.
func _run_cart(l: Load) -> void:
	var v0: float = l.data.from_mps
	var climb := minf(l.t, (RAIL_TOP_MPS - v0) / RAIL_ACCEL)
	var along := v0 * climb + 0.5 * RAIL_ACCEL * climb * climb + RAIL_TOP_MPS * (l.t - climb)
	along = minf(along, float(l.row.roll_m))
	var at := _on_track(l, along)
	l.whole.transform = Transform3D(_track_facing(l, along), at)
	_kick_chocks(l, l.t)
	var puff := int(l.t / RAIL_ORE_EVERY_S)
	if puff != l.data.puff:
		l.data.puff = puff
		_cart_dust(at + Vector3.UP * 2.0, Vector3(1.0, 0.4, 1.4), "rock", -l.fwd(), 7.0, 1)
	for enemy: Node3D in _living():
		var spot := enemy.global_position
		if Vector2(spot.x - at.x, spot.z - at.z).length() < RAIL_REACH_M and absf(_feet(enemy).y - at.y) < 3.0 \
				and not l.data.hit.has(enemy.get_instance_id()):
			l.data.hit[enemy.get_instance_id()] = true
			_hit(l, enemy, CRUSH_FORCE, l.fwd())
	if along >= float(l.row.roll_m):
		_land(l)


# --- down ---

func _land(l: Load) -> void:
	l.state = "down"
	_settle_pose(l)
	var at: Vector3 = l.data.rest
	_sound(LAND_SOUND[l.kind], at, 6.0)
	if l.kind != "log_rick":
		_crush(l)
		_flatten(l, false)
		if l.kind == "rail_cart":
			_cart_dust(at + Vector3.UP * 0.5, _landing_half(l), DUST[l.kind], l.fwd(), 14.0)
		else:
			_dust(at + Vector3.UP * 0.5, _landing_half(l), DUST[l.kind], l.fwd(), 14.0)
		if l.kind == "roof_slab":
			_push_clear(l)
		elif l.kind != "shoring_set":
			_clear_ball(l)
		var shake: Callable = _ctx.get("shake", Callable())
		if shake.is_valid() and _ball().distance_to(at) < SHAKE_REACH_M:
			shake.call(at)
	if l.kind == "ore_bin":
		_drop_cache(l)
	fell.emit(l.id, String(l.row.get("opens", "")))
	_living_changed()


# The final look and solids, with no sound, harm or dust. A retry comes straight here.
func _settle_pose(l: Load) -> void:
	for mark in l.marks:
		mark.visible = true
	match l.kind:
		"ore_cart":
			l.whole.visible = false
			for key in ["chock-1", "chock1"]:
				l.data[key].visible = false
			var at: Vector3 = l.data.rest
			l.after = _model("pit_ore_cart_broken", at, l.basis, l.root)
			_solid(l, l.local(at + Vector3.UP * 0.7), Vector3(3.4, 1.4, 4.2))
		"rail_cart":
			l.whole.visible = false
			for key in ["chock-1", "chock1"]:
				l.data[key].visible = false
			# Wreckage you roll through: it lies on the way down, where a solid would stop a ball.
			l.after = _model("pit_ore_cart_broken", l.data.rest, _track_facing(l, float(l.row.roll_m) - 2.0), l.root)
		"drop_deck":
			var body: AnimatableBody3D = l.data.body
			body.transform = Transform3D(l.basis * Basis(Vector3.RIGHT, deg_to_rad(l.data.tilt)), l.origin)
			body.collision_layer = 1
		"ore_bin":
			l.whole.visible = false
			l.after.visible = true
			l.data.stream.visible = false
			l.data.heap.visible = true
			l.data.heap.scale = Vector3.ONE
			l.data.heap_body.collision_layer = 1
		"shored_brow":
			l.whole.visible = false
			l.after.visible = true
			for wall: StaticBody3D in l.data.wall:
				wall.collision_layer = 0
			l.data.wedge_body.collision_layer = 1
			(l.data.cap as AnimatableBody3D).collision_layer = 0
		"log_rick":
			l.whole.visible = false
			l.after.visible = true
		"shoring_set":
			l.whole.visible = false
			l.after.visible = true
			l.data.late = [l.data.heap]
		"roof_slab":
			l.whole.visible = false
			l.after.visible = true
			_open_sky(l)


func _landing_half(l: Load) -> Vector3:
	match l.kind:
		"drop_deck":
			return Vector3(8.0, 1.0, 6.0)
		"ore_bin":
			return Vector3(HEAP_R, 1.0, HEAP_R)
		"shored_brow":
			return Vector3(10.0, 1.0, 4.0)
		"roof_slab":
			return Vector3(SLAB_HALF.x, 1.0, SLAB_HALF.y)
		"shoring_set":
			return Vector3(SET_HALF_W, 0.8, HEAP_DEPTH)
	return Vector3(3.0, 1.0, 3.0)


## True when `point` (a pair of feet) is where this load comes down.
func _under(l: Load, point: Vector3) -> bool:
	match l.kind:
		"ore_cart", "rail_cart":
			var rest: Vector3 = l.data.rest
			return Vector2(point.x - rest.x, point.z - rest.z).length() < 5.0 and absf(point.y - rest.y) < 4.0
		"drop_deck":
			var p := l.local(point)
			return absf(p.x) < DECK_SIZE.x * 0.5 and p.z > 0.0 and p.z < DECK_SIZE.z and p.y < 1.5
		"ore_bin":
			var rest: Vector3 = l.data.rest
			return Vector2(point.x - rest.x, point.z - rest.z).length() < HEAP_R and absf(point.y - rest.y) < 5.0
		"shored_brow":
			var p := l.local(point)
			return absf(p.x) < 10.0 and p.z > WEDGE[0].x and p.z < WEDGE[1].x and p.y > -2.0 and p.y < 5.0
		"shoring_set":
			var p := l.local(point)
			return absf(p.x) < SET_HALF_W and absf(p.z) < HEAP_DEPTH and p.y > -3.0 and p.y < 5.0
		"roof_slab":
			var p := l.local(point)
			return absf(p.x) < SLAB_HALF.x and absf(p.z) < SLAB_HALF.y and p.y > -3.0 and p.y < 5.0
	return false


# Everything that moves in one step asks the same list, in the order of the tree, which is the same in every run of a
# seed. Whatever may kill or bring a machine has it made anew.
func _living() -> Array:
	if not _share_living or _living_now.is_empty():
		_living_now = _look_who_lives()
	return _living_now


func _living_changed() -> void:
	# A new list: somebody may still be going through the old one.
	_living_now = []


func _look_who_lives() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and not DamageDoor.dead(enemy) and not SiltBoil.set_piece(enemy):
			out.append(enemy)
	return out


static func _feet(enemy: Node3D) -> Vector3:
	var half: Variant = enemy.get("half_height")
	return enemy.global_position - Vector3.UP * float(half if half != null else 0.0)


func _crush(l: Load) -> void:
	for enemy: Node3D in _living():
		if _under(l, _feet(enemy)):
			_hit(l, enemy, CRUSH_FORCE, l.fwd())


# The game's own hit path, so armour, drops, tallies and the kill all count as the player's.
func _hit(l: Load, enemy: Node3D, force: float, push: Vector3) -> void:
	var combat: Variant = _ctx.get("combat")
	if not is_instance_valid(combat):
		return
	var source := "debris:fall_" + l.id
	var baited: bool = enemy.has_method("is_player_baited") and bool(enemy.is_player_baited())
	var cause: String = String(enemy.player_bait_cause()) if baited and enemy.has_method("player_bait_cause") else ""
	var at: Vector3 = enemy.global_position
	var kind := String(enemy.get("kind")) if enemy.get("kind") != null else ""
	var scrap := int(enemy.get("scrap_value")) if enemy.get("scrap_value") != null else 0
	if enemy.has_method("knock"):
		enemy.knock(push + Vector3.UP * 0.4, 14.0)
	combat.strike(enemy, "debris", force, "", source)
	_living_changed()
	if not is_instance_valid(enemy) or DamageDoor.dead(enemy):
		if baited:
			HazardHits.record_baited_kill(kind, at, source, cause, scrap)
	elif enemy.has_method("note_player_bait"):
		enemy.note_player_bait("debris")


func _flatten(l: Load, silent: bool) -> void:
	var flatten: Callable = _ctx.get("flatten", Callable())
	var home := String(l.row.get("falls_on", ""))
	if home != "" and flatten.is_valid():
		flatten.call(home, silent)
		_living_changed()


func _drop_cache(l: Load) -> void:
	if _broken.has("fall_%s_cache" % l.id):
		return
	var id := "fall_%s_cache" % l.id
	_ctx.pieces.add_piece({"id": id, "tier": 3, "at": l.data.rest + Vector3.UP * (HEAP_H + 0.6),
		"size": Vector3(1.6, 1.3, 1.6), "hp": 30.0, "scrap_reward": 18, "family": "scrap",
		"on_break": func(part: String, _at: Vector3) -> void: _broken[part] = true})


# Nothing is left inside what fell: a caught ball is set on top, or out to the side, with its speed as it was.
func _clear_ball(l: Load) -> void:
	var ball := _ball()
	if ball == Vector3.INF:
		return
	var to := Vector3.INF
	var p := l.local(ball)
	match l.kind:
		"ore_cart":
			var rest: Vector3 = l.data.rest
			var q := l.basis.inverse() * (ball - rest)
			if absf(q.x) < 1.7 + BALL_R and absf(q.z) < 2.1 + BALL_R and q.y < 1.4 + BALL_R:
				to = Vector3(ball.x, rest.y + 1.4 + BALL_R + 0.1, ball.z)
		"ore_bin":
			var rest: Vector3 = l.data.rest
			var r := Vector2(ball.x - rest.x, ball.z - rest.z).length()
			var top := rest.y + heap_top(r)
			if r < HEAP_CONES[0].x and ball.y - BALL_R < top and ball.y > rest.y - 2.0:
				to = Vector3(ball.x, top + BALL_R + 0.2, ball.z)
		"shored_brow":
			if absf(p.x) < 9.8 + BALL_R and p.z > WEDGE[0].x - BALL_R and p.z < WEDGE[1].x and p.y > -1.0:
				var top := _wedge_top(p.z)
				if p.y - BALL_R < top:
					to = l.world(Vector3(p.x, top + BALL_R + 0.2, maxf(p.z, WEDGE[0].x + BALL_R)))
		"drop_deck":
			var a := deg_to_rad(float(l.data.tilt))
			var under := -p.z * tan(a) - DECK_SIZE.y
			if absf(p.x) < DECK_SIZE.x * 0.5 + BALL_R and p.z > 0.0 and p.z < DECK_SIZE.z * cos(a) + BALL_R \
					and p.y < -p.z * tan(a):
				var room := l.origin.y + under - _height(ball)
				if room < BALL_R * 2.0 + 0.4:
					if -p.z * tan(a) - p.y + BALL_R < LIFT_MAX_M * 0.5:
						to = l.world(Vector3(p.x, -p.z * tan(a) + BALL_R + 0.3, p.z))
					else:
						var side := signf(p.x) if p.x != 0.0 else 1.0
						to = l.world(Vector3(side * (DECK_SIZE.x * 0.5 + BALL_R + 0.6), 0.0, p.z))
						to.y = _height(to) + BALL_R + 0.1
	if to != Vector3.INF:
		_ctx.player.shift_to(to)


## How high the poured heap is this far from its middle.
static func heap_top(r: float) -> float:
	for k in HEAP_CONES.size() - 1:
		var low: Vector2 = HEAP_CONES[k]
		var high: Vector2 = HEAP_CONES[k + 1]
		if r >= high.x:
			return lerpf(low.y, high.y, clampf((low.x - r) / (low.x - high.x), 0.0, 1.0))
	return HEAP_H


static func _wedge_top(z: float) -> float:
	for i in range(2, WEDGE.size() - 1):
		var a: Vector2 = WEDGE[i]
		var b: Vector2 = WEDGE[i + 1]
		if z <= a.x and z >= b.x:
			return lerpf(a.y, b.y, (a.x - z) / (a.x - b.x))
	return WEDGE[WEDGE.size() - 1].y if z < WEDGE[WEDGE.size() - 1].x else 0.0


# --- logs ---

func _start_logs(l: Load) -> void:
	var v: Vector3 = l.data.get("ball_velocity", Vector3.ZERO)
	# Fast enough from a standing hit to clear the lip and cross the bench below.
	var speed := clampf(12.0 + maxf(0.0, v.dot(l.fwd())) * 0.4, 12.0, 18.0)
	var path := _roll_path(l.origin, l.fwd(), speed, float(l.row.get("roll_m", 45.0)))
	var logs: Array = []
	for i in LOG_SEATS.size():
		var stick := RollingLog.new()
		stick.node = _model("log", l.origin, l.basis, l.root)
		stick.facing = l.basis
		stick.seat = LOG_SEATS[i]
		stick.delay = 0.09 * [3, 2, 0, 4, 1][i]
		stick.path = path.path
		stick.run = path.run
		stick.moving = true
		logs.append(stick)
		_pose_log(stick)
	l.data.logs = logs


# Where a log goes from `from` heading `dir`: down the ground, over a lip, to rest or against a wall.
func _roll_path(from: Vector3, dir: Vector3, speed: float, reach: float) -> Dictionary:
	var at := Vector3(from.x, _height(from) + LOG_R, from.z)
	var path := PackedVector3Array([at])
	var run := PackedFloat32Array([0.0])
	var g := float(_ctx.gravity)
	var v := speed
	var vy := 0.0
	var gone := 0.0
	for i in LOG_STEPS:
		var next := at + dir * v * LOG_DT
		var ground := _height(next) + LOG_R
		if ground - at.y > 0.9:
			break
		vy -= g * LOG_DT
		var y := at.y + vy * LOG_DT
		if y <= ground + 0.05:
			vy = minf(0.0, (ground - at.y) / LOG_DT)
			y = ground
			var slope := clampf(at.y - (_height(at + dir) + LOG_R), -0.8, 0.8)
			v += (g * slope * 0.6 - LOG_DRAG - (12.0 if gone > reach else 0.0)) * LOG_DT
		at = Vector3(next.x, y, next.z)
		gone += v * LOG_DT
		path.append(at)
		run.append(gone)
		if v <= 0.5:
			break
		v = minf(v, 26.0)
	return {"path": path, "run": run}


func _pose_log(stick: RollingLog) -> void:
	var t := maxf(0.0, stick.t - stick.delay)
	var k := mini(int(t / LOG_DT), stick.path.size() - 1)
	var frac := clampf(t / LOG_DT - k, 0.0, 1.0)
	var next := mini(k + 1, stick.path.size() - 1)
	var at := stick.path[k].lerp(stick.path[next], frac)
	stick.rolled = lerpf(stick.run[k], stick.run[next], frac)
	# A log leaves its seat in the stack as it starts to roll.
	var seated := clampf(1.0 - t * 3.0, 0.0, 1.0)
	var yaw := (stick.seat.x * 0.14) * (1.0 - seated)
	at += stick.facing.z * stick.seat.x * (1.0 + (1.0 - seated) * 1.6) + Vector3.UP * (stick.seat.y - LOG_R) * seated
	stick.node.transform = Transform3D(stick.facing * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, stick.rolled / LOG_R), at)
	stick.moving = k < stick.path.size() - 1


func _step_logs(l: Load, delta: float) -> void:
	var ball := _ball()
	var player: Variant = _ctx.get("player")
	var v: Vector3 = player.state.velocity if is_instance_valid(player) else Vector3.ZERO
	var flat := Vector3(v.x, 0.0, v.z)
	for stick: RollingLog in l.data.logs:
		if stick.moving:
			stick.t += delta
			_pose_log(stick)
			if stick.t > stick.delay:
				_log_hits(l, stick)
		if ball == Vector3.INF or flat.length() < LOG_KICK_SPEED or _clock - stick.kicked_at < LOG_KICK_GAP_S:
			continue
		if not stick.moving and _touches(stick, ball, BALL_R + LOG_R + 0.2):
			_kick_log(stick, flat)


func _touches(stick: RollingLog, point: Vector3, reach: float) -> bool:
	var p := stick.node.global_transform.affine_inverse() * point
	var near := Vector3(clampf(p.x, -LOG_LEN * 0.5, LOG_LEN * 0.5), 0.0, 0.0)
	return p.distance_to(near) < reach


func _log_hits(l: Load, stick: RollingLog) -> void:
	for enemy: Node3D in _living():
		if stick.struck.has(enemy.get_instance_id()):
			continue
		var reach: float = float(enemy.get("half_height") if enemy.get("half_height") != null else 0.8) + LOG_R + 0.3
		if not _touches(stick, enemy.global_position, reach):
			continue
		stick.struck[enemy.get_instance_id()] = true
		_hit(l, enemy, LOG_FORCE, stick.facing.z)
		_sound("destructible_timber", stick.node.global_position, 2.0)


func _kick_log(stick: RollingLog, flat: Vector3) -> void:
	stick.kicked_at = _clock
	var dir := flat.normalized()
	var at := stick.node.global_position
	var path := _roll_path(at, dir, minf(22.0, flat.length() * 1.1), 30.0)
	stick.path = path.path
	stick.run = path.run
	stick.t = 0.0
	stick.delay = 0.0
	stick.seat = Vector2(0.0, LOG_R)
	stick.facing = Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP, dir)
	stick.struck = {}
	stick.moving = true
	_sound("destructible_timber", at, 0.0, 1.2)


# --- a shoring set ---

func _make_set(l: Load) -> void:
	l.whole = _model("sink_shoring_set", l.origin, l.basis, l.root)
	l.after = _model("sink_shoring_set_collapsed", l.origin, l.basis, l.root)
	l.after.visible = false
	l.data.rest = l.origin
	for side in [-1, 1]:
		_part(l, "post%d" % side, Vector3(side * SET_POST_X, SET_TALL * 0.5, 0.0), Vector3(0.9, SET_TALL, 0.9), 30.0)
	l.needs = 1
	for view: MeshInstance3D in l.after.find_children("*", "MeshInstance3D", true, false):
		var to_load := l.after.transform.affine_inverse() * l.root.global_transform.affine_inverse() * view.global_transform
		GroundLie.view(view, to_load, _on_ground.bind(l))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_laid_set(l))
	l.data.heap = {"body": _body(l, shape, Transform3D(l.basis, l.origin), false),
		"half": Vector2(LOW_CREST_M + low_reach(0.0), low_reach(0.0)), "high": LOW_HIGH}


# A point of the level load at the same height above the ground as it is.
func _on_ground(at: Vector3, l: Load) -> Vector3:
	return Vector3(at.x, at.y + _height(l.world(at)) - l.origin.y, at.z)


# The low heap over the ground as it is, square by square, down to where it is under the ground on every side.
func _laid_set(l: Load) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var reach := low_reach(LAID_UNDER)
	var along := ceili((LOW_CREST_M + reach) / SET_NET_M)
	var across := ceili(reach / SET_NET_M)
	for i in range(-along, along):
		for k in range(-across, across):
			var corners := [Vector2i(i, k), Vector2i(i + 1, k), Vector2i(i + 1, k + 1), Vector2i(i, k + 1)].map(func(c: Vector2i) -> Vector3:
				var out := Vector2(maxf(absf(c.x * SET_NET_M) - LOW_CREST_M, 0.0), c.y * SET_NET_M).length()
				return _on_ground(Vector3(c.x * SET_NET_M, low_height(out), c.y * SET_NET_M), l))
			faces.append_array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])
	return faces


# How far outside its crest the low heap has come down to this height.
static func low_reach(height: float, high := LOW_HIGH, slope := LOW_SLOPE) -> float:
	return LOW_ROUND_M * 0.5 + (high - height) / slope


# How high the low heap still is this far outside its crest.
static func low_height(out: float, high := LOW_HIGH, slope := LOW_SLOPE) -> float:
	return high - slope * (out * out / (2.0 * LOW_ROUND_M) if out < LOW_ROUND_M else out - LOW_ROUND_M * 0.5)


static func low_heap(high := LOW_HIGH, crest_m := LOW_CREST_M) -> PackedVector3Array:
	var points := PackedVector3Array()
	for out: float in [0.0, LOW_ROUND_M / 3.0, LOW_ROUND_M * 2.0 / 3.0, LOW_ROUND_M, low_reach(LOW_UNDER, high)]:
		var y := low_height(out, high)
		for side: float in [1.0, -1.0]:
			for k in 2 * LOW_TURN + 1:
				var a := PI * (float(k) / (2 * LOW_TURN) - 0.5)
				points.append(Vector3(side * (crest_m + cos(a) * out), y, sin(a) * out))
	return points


# --- a roof on timbers ---

# The first load of a group stands the timbers; every slab of it hangs on all of them.
func _make_roof(l: Load) -> void:
	l.data.top = float(l.row.get("top_m", ROOF_H))
	var group := String(l.row.group)
	l.data.group = group
	l.data.rank = _loads.filter(func(o: Load) -> bool: return String(o.data.get("group", "")) == group).size()
	var high := Vector3.UP * float(l.data.top)
	l.whole = _model("sink_roof_slab", l.origin + high, l.basis, l.root)
	_model("sink_roof_rim", l.origin + high, l.basis, l.root)
	l.after = _model("sink_roof_slab_broken", l.origin, l.basis, l.root)
	l.after.visible = false
	_make_chunks(l)
	l.data.rest = l.origin
	l.data.beams = []
	var posts: Array = l.row.get("posts", [])
	if posts.is_empty():
		_tie_slab(l, _group(group)[0])
		return
	l.data.timbers = {}
	for i in posts.size():
		var foot := Vector3(float(posts[i][0]), 0.0, float(posts[i][1]))
		foot.y = _height(foot)
		var tall := l.origin.y + float(l.data.top) - foot.y
		var whole := _model("sink_room_timber", foot, l.basis, l.root)
		whole.scale = Vector3(1.0, tall / ROOF_H, 1.0)
		var snap := _model("sink_room_timber_snap", foot, l.basis, l.root)
		snap.visible = false
		var part := "post%d" % i
		l.data.timbers[part] = {"whole": whole, "snap": snap, "foot": foot, "t": -1.0, "way": Vector3.ZERO}
		_part(l, part, l.local(foot + Vector3.UP * tall * 0.5), Vector3(1.2, tall, 1.2), POST_HP)
	_ring_beams(l)
	_tie_slab(l, l)


# The roof the timbers hold up: a beam from each head to the next one round.
func _ring_beams(owner: Load) -> void:
	var names: Array = owner.data.timbers.keys()
	var middle := Vector3.ZERO
	for part: String in names:
		middle += (owner.data.timbers[part].foot as Vector3) / names.size()
	names.sort_custom(func(a: String, b: String) -> bool:
		var u: Vector3 = owner.data.timbers[a].foot - middle
		var v: Vector3 = owner.data.timbers[b].foot - middle
		return atan2(u.x, u.z) < atan2(v.x, v.z))
	for i in names.size():
		var next: String = names[(i + 1) % names.size()]
		owner.data.beams.append({"posts": [names[i], next], "node": _beam(owner, _head(owner, names[i]), _head(owner, next))})


# A slab hangs from the two heads nearest to it.
func _tie_slab(slab: Load, owner: Load) -> void:
	if not owner.data.has("timbers"):
		return
	var names: Array = owner.data.timbers.keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		return (owner.data.timbers[a].foot as Vector3).distance_squared_to(slab.origin) \
			< (owner.data.timbers[b].foot as Vector3).distance_squared_to(slab.origin))
	var hook := slab.origin + Vector3.UP * (float(slab.data.top) + 1.5)
	for part: String in names.slice(0, 2):
		slab.data.beams.append({"posts": [part], "node": _beam(slab, _head(owner, part), hook)})


func _head(owner: Load, part: String) -> Vector3:
	var foot: Vector3 = owner.data.timbers[part].foot
	return Vector3(foot.x, owner.origin.y + float(owner.data.top) - 0.5, foot.z)


func _beam(l: Load, from: Vector3, to: Vector3) -> MeshInstance3D:
	var beam := MeshInstance3D.new()
	if _beam_material == null:
		_beam_material = Palette.solid(BEAM_COLOUR)
		Palette.surface_grain(_beam_material)
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.8, from.distance_to(to))
	beam.mesh = box
	beam.material_override = _beam_material
	l.root.add_child(beam)
	beam.transform = Transform3D(Basis.looking_at(to - from), (from + to) * 0.5)
	return beam


# A beam is gone once either timber under it is.
func _drop_beams(group: String, part: String) -> void:
	for l: Load in _group(group):
		for beam: Dictionary in l.data.get("beams", []):
			if part in beam.posts:
				beam.node.visible = false


func _make_chunks(l: Load) -> void:
	var chunks: Array = []
	for node: MeshInstance3D in l.after.find_children("Chunk_*", "MeshInstance3D", true, false):
		var box: AABB = node.transform * node.get_aabb()
		var mid := box.get_center()
		var out := Vector3(mid.x, 0.0, mid.z).normalized() * CHUNK_SPREAD_M
		var h := box.size.y * CHUNK_FLAT
		var spot := l.world(Vector3(mid.x, 0.0, mid.z) + out)
		spot.y = _height(spot)
		var lean := _lean(spot, CHUNK_LEAN_M)
		var laid := _laid_heap(spot, h - CHUNK_SINK_M)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(laid.faces)
		var body := _body(l, shape, Transform3D(Basis.IDENTITY, spot), false)
		chunks.append({"node": node, "lean": l.basis.inverse() * lean * l.basis, "home": node.transform, "mid": Vector3(mid.x, 0.0, mid.z), "out": out,
			"half": Vector2.ONE * low_reach(LAID_UNDER, h, LAID_SLOPE), "high": laid.top, "body": body, "lift": spot.y - l.origin.y})
	l.data.chunks = chunks
	l.data.spread = -1.0


# A low heap laid over the ground as it is: every point of it is as far above the ground under it as the level heap is,
# so it leaves no foot in the air below a brow and no hollow above it.
func _laid_heap(at: Vector3, high: float) -> Dictionary:
	var rings: Array[PackedVector3Array] = []
	var top := -INF
	for i in LAID_RINGS + 1:
		var out := low_reach(LAID_UNDER, high, LAID_SLOPE) * i / LAID_RINGS
		var ring := PackedVector3Array()
		for k in LAID_SIDES:
			var a := TAU * k / LAID_SIDES
			var point := Vector3(cos(a) * out, 0.0, sin(a) * out)
			point.y = _height(at + point) - at.y + low_height(out, high, LAID_SLOPE)
			top = maxf(top, point.y)
			ring.append(point)
		rings.append(ring)
	var faces := PackedVector3Array()
	for i in LAID_RINGS:
		for k in LAID_SIDES:
			var next := (k + 1) % LAID_SIDES
			faces.append_array([rings[i][k], rings[i + 1][k], rings[i + 1][next]])
			if i > 0:
				faces.append_array([rings[i][k], rings[i + 1][next], rings[i][next]])
	return {"faces": faces, "top": top}


# How the ground leans over this reach.
func _lean(at: Vector3, reach: float) -> Basis:
	var along_x := Vector3(2.0 * reach, _height(at + Vector3.RIGHT * reach) - _height(at + Vector3.LEFT * reach), 0.0)
	var along_z := Vector3(0.0, _height(at + Vector3.BACK * reach) - _height(at + Vector3.FORWARD * reach), 2.0 * reach)
	return Basis(Quaternion(Vector3.UP, along_z.cross(along_x).normalized()))


# `u` 0 is the slab as it hit, 1 the pieces lying apart and flat.
func _pose_chunks(l: Load, u: float) -> void:
	for c: Dictionary in l.data.chunks:
		var flat := Basis.from_scale(Vector3(1.0, lerpf(1.0, CHUNK_FLAT, u), 1.0))
		var at: Vector3 = c.mid + c.out * u + Vector3.UP * float(c.lift) * u
		(c.node as Node3D).transform = Transform3D(Basis.IDENTITY.slerp(c.lean, u) * flat, at) * Transform3D(Basis.IDENTITY, -c.mid) * c.home


# A heap or a slab piece turns solid only once the ball is clear of it, so a fall never holds or
# moves the ball.
func _harden(l: Load) -> void:
	var ball := _ball()
	var waiting: Array = []
	for c: Dictionary in l.data.late:
		var body: StaticBody3D = c.body
		if ball != Vector3.INF:
			var p := body.global_transform.affine_inverse() * ball
			if absf(p.x) < c.half.x + BALL_R + 0.5 and absf(p.z) < c.half.y + BALL_R + 0.5 and p.y < float(c.high) + BALL_R + 0.5 and p.y > -4.0:
				waiting.append(c)
				continue
		body.collision_layer = 1
	l.data.late = waiting


func _step_roof(l: Load, delta: float) -> void:
	if l.data.has("timbers"):
		for part: String in l.data.timbers:
			var timber: Dictionary = l.data.timbers[part]
			if timber.t >= 0.0 and timber.t < TOPPLE_S:
				timber.t = minf(TOPPLE_S, timber.t + delta)
				_pose_timber(timber)
	if l.state != "down":
		return
	if l.data.spread < 1.0:
		l.data.spread = minf(1.0, l.data.spread + delta / CHUNK_BREAK_S)
		_pose_chunks(l, l.data.spread)


# The timber goes over the way the ball was heading, its two halves flat on the floor and no longer solid.
func _topple(l: Load, part: String) -> void:
	var timber: Variant = l.data.timbers.get(part)
	if timber == null or timber.t >= 0.0:
		return
	var player: Variant = _ctx.get("player")
	var v: Vector3 = player.state.velocity if is_instance_valid(player) else Vector3.ZERO
	var way := Vector3(v.x, 0.0, v.z)
	if way.length() < 1.0:
		way = (timber.foot as Vector3) - _ball() if _ball() != Vector3.INF else l.fwd()
		way.y = 0.0
	timber.way = way.normalized() if way.length() > 0.01 else l.fwd()
	timber.t = 0.0
	timber.whole.visible = false
	timber.snap.visible = true
	_drop_beams(l.data.group, part)
	_dust((timber.foot as Vector3) + Vector3.UP * 9.0, Vector3(1.0, 2.0, 1.0), "timber", timber.way, 10.0)
	_sound("destructible_timber", (timber.foot as Vector3) + Vector3.UP * 2.0, 4.0, 0.8)


func _pose_timber(timber: Dictionary) -> void:
	var u: float = timber.t / TOPPLE_S
	var fall := u * u
	var way: Vector3 = timber.way
	var snap: Node3D = timber.snap
	var back := snap.global_transform.basis.inverse()
	var local_way := (back * way).normalized()
	var axis := Vector3.UP.cross(local_way).normalized()
	var bot := snap.find_child("BotHalf", true, false) as Node3D
	if bot != null:
		bot.transform = Transform3D(Basis(axis, PI * 0.49 * fall), Vector3.UP * 0.8 * fall)
	var top := snap.find_child("TopHalf", true, false) as Node3D
	if top != null:
		var pivot := Vector3(0.0, 13.3, 0.0)
		var turn := Basis(axis, PI * 0.5 * fall)
		var to := pivot.lerp(local_way * 13.0 + Vector3.UP * 0.8, fall)
		top.transform = Transform3D(turn, to - turn * pivot)


func _group(group: String) -> Array:
	return _loads.filter(func(o: Load) -> bool: return String(o.data.get("group", "")) == group)


func _taken(owner: Load) -> int:
	return owner.parts.filter(func(id: String) -> bool: return _broken.has(id)).size()


# Every `needs` timbers gone brings down the next slab of the group, in the order of its rows.
func _weaken_roof(owner: Load) -> void:
	var taken := _taken(owner)
	for l: Load in _group(owner.data.group):
		if l.state == "held" and taken >= l.needs * (int(l.data.rank) + 1):
			_trigger(l)
		elif l.state == "held":
			_dust(l.world(Vector3(0.0, float(l.data.top) - 1.0, 0.0)), Vector3(4.0, 0.5, 2.0), "rock", Vector3.DOWN, 4.0)


func _open_sky(l: Load) -> void:
	var sky_open: Callable = _ctx.get("sky_open", Callable())
	if sky_open.is_valid() and bool(_ctx.get("draw", true)):
		sky_open.call(l.root, _lamps, l.origin, float(l.data.top))
		_lamps += 1
	for beam: Dictionary in l.data.beams:
		if (beam.posts as Array).size() == 1:
			beam.node.visible = false
	if l.data.spread < 0.0:
		l.data.spread = 0.0
	l.data.late = (l.data.chunks as Array).duplicate()


# A ball under the landing is sent on along its own line, or out from the middle if it was still.
func _push_clear(l: Load) -> void:
	var ball := _ball()
	var player: Variant = _ctx.get("player")
	if ball == Vector3.INF or not is_instance_valid(player) or not player.has_method("add_velocity"):
		return
	var p := l.local(ball)
	if absf(p.x) > SLAB_HALF.x + 2.5 or absf(p.z) > SLAB_HALF.y + 2.5 or p.y > 6.0 or p.y < -4.0:
		return
	var v: Vector3 = player.state.velocity
	var way := Vector3(v.x, 0.0, v.z)
	if way.length() < 1.0:
		way = Vector3(ball.x - l.origin.x, 0.0, ball.z - l.origin.z)
	if way.length() < 0.1:
		way = l.fwd()
	player.add_velocity(way.normalized() * ROOF_PUSH)


func _restore_roof(l: Load) -> void:
	var owner: Load = _group(l.data.group)[0]
	if l == owner:
		for part_id in l.parts:
			if _broken.has(part_id):
				_ctx.pieces.settle_broken(part_id)
				_show_broken(l, part_id)
		for part: String in l.data.timbers:
			var timber: Dictionary = l.data.timbers[part]
			if timber.t >= 0.0:
				timber.t = TOPPLE_S
				_pose_timber(timber)
	if _taken(owner) < l.needs * (int(l.data.rank) + 1):
		return
	l.state = "down"
	l.data.spread = 1.0
	_pose_chunks(l, 1.0)
	_settle_pose(l)
	_flatten(l, true)


# --- a retry ---

func _restore(l: Load) -> void:
	if l.kind == "roof_slab":
		_restore_roof(l)
		return
	var taken := 0
	for part_id in l.parts:
		if _broken.has(part_id):
			taken += 1
			_ctx.pieces.settle_broken(part_id)
			_show_broken(l, part_id)
	if _broken.has(l.data.get("planks", "")):
		taken = l.needs
	l.broken = taken
	if taken < l.needs or l.needs == 0:
		if l.kind == "drop_deck" and taken > 0:
			_pose_deck(l, DECK_SAG_DEG * float(taken) / float(l.needs) * 0.6)
		return
	l.state = "down"
	_let_go(l)
	if l.kind == "ore_cart":
		_plan_cart(l)
	elif l.kind == "rail_cart":
		_plan_rail(l)
	_settle_pose(l)
	_flatten(l, true)
	if l.kind == "ore_bin":
		_drop_cache(l)
	if l.kind == "log_rick":
		_start_logs(l)
		for stick: RollingLog in l.data.logs:
			stick.t = 30.0
			_pose_log(stick)
