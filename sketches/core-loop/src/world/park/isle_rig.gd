extends Node


const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Augments := preload("res://src/movement/augments.gd")
const Granite := preload("res://assets/shaders/keel_road.gdshader")
const LandingWave := preload("res://src/world/park/landing_wave.gd")
const Landing := preload("res://src/world/park/isle_landing.gd")
const WheelSign := preload("res://src/world/park/wheel_sign.gd")

const TETHER := "tether"
const TETHER_LENGTH := 13.0
const TETHER_GIRTH := 2.0
const GRIP := Vector3(0.0, 3.0, 0.0)
const TIP_LOCAL := Vector3(0.0, -118.0, 0.0)
const MOUNTING := "under_island"
const SEEK_EVERY := 0.5
# What the mountain can be brought to.
const HANGING := "hanging"
const FALLING := "falling"
const LANDED := "landed"


class IsleTip:
	extends AnimatableBody3D
	var _bite := Vector3.ZERO
	var _velocity := Vector3.ZERO
	var _was := Transform3D.IDENTITY

	func anchor_point(point: Vector3, from = null) -> Vector3:
		if from is Vector3:
			_bite = global_transform.affine_inverse() * point
		return global_transform * _bite

	func anchor_velocity() -> Vector3:
		return _velocity

	func staggered() -> bool:
		return false

	func track(delta: float) -> void:
		var now := global_transform
		_velocity = (now * _bite - _was * _bite) / delta if delta > 0.0 else Vector3.ZERO
		_was = now


var landmark: Node3D
var tip: IsleTip
var tether: MeshInstance3D
var rest := Transform3D.IDENTITY
var warden: Node3D = null
var tilt_deg := 0.0
var sink := 0.0
var _seek_left := 0.0
var _release := -1.0
var _from: Transform3D
var _ground
var _pilot
# The ball's body, which passes through the tip as long as the mountain hangs.
var _passer: PhysicsBody3D
var _road: StaticBody3D
# The same before it lies there: made ready while the mountain still falls.
var _rock: StaticBody3D
var _rising := 0.0
var _shade: Decal
var _stamp: Decal
var _dust: CPUParticles3D
# Dust and stones of the blow.
var _litter := []
var _wave: LandingWave
var _clear_view := false
var _down := false
var _start := -1.0
# Where the tip goes in, and where it is meant to go in while the ball still turns. Beside the way to the gates or free?
var _seat := Vector3.ZERO
var _wish := Vector3.ZERO
var _free := false
var _asks := 0.0
var _look := Vector3.ZERO
var _turns := 0.0
# When the fall begins.
var _hush := HUSH_S
# What lies there and goes under.
var _under: Array[Node3D] = []
var _shade_from := Vector3.ZERO
const SHADE_REACH := 300.0
# One that nobody saw fall stands here beside the road to the gates.
const CREST_REST := 80.0
const GATES_AT := 146.0
# From the last blow until the mountain stands, and how much of it is its fall. When a ball would be out of the bowl by
# then the fall begins earlier, but the Warden always lies first.
const LANDS_S := 4.4
const LIFT_TIME := 2.5
const HUSH_S := LANDS_S - LIFT_TIME
# The tip strikes the ground at its full speed, and bores in to where it stays, slower and slower.
const SINKS_S := 0.42
const SINKS_SLOWER := 1.3
const HUSH_LEAST_S := 1.0
# It goes with a ball that turns until here. Then it comes to rest over the Warden, who lies still from the second on.
const FOLLOWS_S := 2.85
const SETTLES_S := 3.1
# The rock is made in a step of its own, after the dust.
const ROCK_MADE_S := 3.2
const ASKS_EVERY_S := 0.1
const GOES_WITH := 2.5
# So many degrees inside the edge of the picture.
const INSIDE_DEG := 6.0
const SWAY_DEG := 1.6
const SHADE_ALPHA := 0.6
const LANDED_FACT := "isle_landed"
# The tip stands beside the road and stuck in the ground, in a heap of what it broke. The road is low, so that a ball
# without any push still gets over it.
const ASIDE_M := Landing.ROAD_BESIDE_M
# So deep that the iron ring and the ends of the stays are under the ground: they stand out over the solid rock, and a
# ball would roll in under them.
const STUCK_M := 10.0
const ROAD_RISE_M := 2.4
const ROAD_RUN_M := 40.0
const ROAD_LANE_M := 10.0
const ROAD_EDGE_M := 24.0
# The rock widens upwards from the tip. A ball within this has not left the room it stands in.
const TIP_ROOM_M := 7.0
const TIP_WIDENS := 0.45
const HEAP_M := 5.0
const HEAP_REACH := Vector2(4.0, 13.0)
# A ball so far from its middle is off the heap and the stones that lean on it. Round it the ground stays the ball's.
const HEAP_ROOM_M := 26.0
const HEAP_CELL_M := 2.0
const HEAP_UNDER_M := 0.4
# The hill comes up in the dust of the blow.
const RISE_S := Vector2(0.55, 1.0)
const RISE_FROM_M := 6.0
const RESEAT_S := 0.62
# How hard the camera shakes when it goes in. The camera leaves it out for a pilot who wants little motion.
const LAND_SHAKE := 1.0
# Slabs that broke where it struck and lean against it, all round but for the side of the road. For each: which one, how
# many times its size, how far round from the side away from the road, and how steep it stands.
const SLABS := ["res://assets/models/rubble/w3_slab_a_lod1.glb", "res://assets/models/rubble/w3_slab_b_lod1.glb",
		"res://assets/models/rubble/w3_slab_c_lod1.glb", "res://assets/models/rubble/w3_slab_d_lod1.glb"]
const LEANING := [[1, 3.3, -66.0, 42.0], [3, 3.6, -42.0, 55.0], [2, 3.0, 2.0, 46.0], [0, 4.2, 44.0, 58.0],
		[1, 3.1, 68.0, 40.0]]
const LEAN_AT_M := 9.5
const LEAN_BURIED_M := 0.8
# Corners this close are one.
const WELD_M := 0.002

const STONE_DUST := Color(0.5, 0.485, 0.455)

static var _cut: Array = []


static func _reset() -> void:
	_cut.clear()


static func attach(node: Node3D, tip_shape: CollisionShape3D = null) -> Node:
	var rig = load("res://src/world/park/isle_rig.gd").new()
	rig.name = "IsleRig"
	rig.landmark = node
	rig.rest = node.transform
	if tip_shape != null:
		var body := IsleTip.new()
		body.name = "IsleTip"
		body.collision_layer = Augments.WORLD_MASK
		body.collision_mask = 0
		body.top_level = true
		body.sync_to_physics = false
		body.add_to_group(Augments.ANCHOR_GROUP)
		body.add_to_group(Augments.WORLD_ANCHOR_GROUP)
		body.add_child(tip_shape)
		node.add_child(body)
		rig.tip = body
	var found := node.find_child(TETHER, true, false)
	if found is MeshInstance3D:
		rig.tether = found
	node.add_child(rig)
	rig.process_physics_priority = 100
	return rig


func _exit_tree() -> void:
	if is_instance_valid(_rock):
		_rock.free()


func _ready() -> void:
	add_to_group("island_rig")
	_stones_of()
	if tip != null:
		tip.global_transform = landmark.global_transform
		tip._was = tip.global_transform
	_aim_tether()


# The one way to change what holds the mountain. "hanging": as it was built, whatever a fight before did to it.
# "falling": the last blow is struck and nobody holds it any more. "landed": as its fall leaves it, at once and unseen.
func bring_to(what: String, terrain, player) -> void:
	_ground = terrain
	_pilot = player
	match what:
		HANGING:
			_put_back()
			_hold_up()
		FALLING:
			_let_go()
			_release = 0.0
			_from = landmark.transform
			_ask_place()
			_seat = _wish
		LANDED:
			# One that has come down already stays where it fell. Its road goes for a ball that is put down in its way, and
			# comes up again when that ball has rolled off.
			if not _down:
				_put_back()
				_let_go()
				_stand()
			elif has_road() and not _road_is_clear():
				_take_road_away()
				set_physics_process(true)


# The posts by a wheel that lifts a ball to the ropes.
func wheel_sign() -> Node3D:
	return WheelSign.new()


func state() -> String:
	if _down:
		return LANDED
	return FALLING if _release >= 0.0 else HANGING


func has_road() -> bool:
	return is_instance_valid(_road)


# Did it come down beside the way to the gates? Then a road leads over the rock there. Elsewhere there is only its heap.
func leads_to_gates() -> bool:
	return not _free


# Has it begun to fall?
func drops() -> bool:
	return _release >= 0.0 and _start >= 0.0


# Nothing is left of the fight before.
func _put_back() -> void:
	for node in [_shade, _stamp] + _litter:
		if is_instance_valid(node):
			node.queue_free()
	_litter.clear()
	_wave = null
	_shade = null
	_stamp = null
	_take_road_away()
	_release = -1.0
	_start = -1.0
	_down = false
	_seat = rest.origin + Vector3(ASIDE_M, 0.0, CREST_REST)
	_wish = _seat
	_free = false
	_asks = 0.0
	_look = Vector3.ZERO
	_turns = 0.0
	_hush = HUSH_S
	_under.clear()
	warden = null
	_seek_left = 0.0
	_put(rest)
	set_physics_process(true)


func _take_road_away() -> void:
	if is_instance_valid(_rock):
		_rock.free()
	_rock = null
	if is_instance_valid(_road):
		# What was lifted onto it takes its seat on the bare ground again.
		_road.collision_layer = 0
		_road.get_parent().remove_child(_road)
		_road.queue_free()
		_ground.surface_moved()
	_road = null
	_rising = 0.0


func _put(place: Transform3D) -> void:
	landmark.transform = place
	tilt_deg = rad_to_deg(place.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion()))
	sink = rest.origin.y - place.origin.y
	if tip != null:
		tip.global_transform = landmark.global_transform
		tip._was = tip.global_transform


# Nobody was there when it came down: the tip stands, and the road lies there, without any dust.
func _stand() -> void:
	_put(Transform3D(rest.basis, _place()))
	_from = landmark.transform
	_release = LIFT_TIME + SINKS_S
	_start = 0.0
	_down = true
	_harden()
	# With a ball in its way the road comes up later, like after a fall.
	if _road_is_clear():
		_lay_road()
		_rising = RISE_S.y
		_ground.surface_moved()
		set_physics_process(not _is_solid())


func _physics_process(delta: float) -> void:
	if _release >= 0.0:
		_land(delta)
		return
	if not _has_hand():
		_seek_left -= delta
		if _seek_left <= 0.0:
			_seek_left = SEEK_EVERY
			warden = find_hand(get_tree(), landmark.global_position)
	pose(_driver())
	if tip != null:
		tip.track(delta)


func pose(driver) -> void:
	tilt_deg = float(driver.island_tilt_deg) if driver != null else 0.0
	sink = float(driver.island_sink) if driver != null else 0.0
	var away: Vector3 = driver.tilt_away if driver != null else Vector3.ZERO
	var basis := rest.basis
	var axis := away.cross(Vector3.UP)
	if absf(tilt_deg) > 0.0 and axis.length() > 0.001:
		basis = Basis(axis.normalized(), deg_to_rad(tilt_deg)) * basis
	var posed := Transform3D(basis, rest.origin + Vector3.DOWN * sink)
	if not posed.is_equal_approx(landmark.transform):
		landmark.transform = posed
	if tip != null and not tip.global_transform.is_equal_approx(landmark.global_transform):
		tip.global_transform = landmark.global_transform
	if is_instance_valid(_shade):
		# The broad top throws it, so it runs ahead over the bowl the way the mountain leans.
		var lead := away * SHADE_REACH * sin(deg_to_rad(tilt_deg))
		_shade.global_position = rest.origin + Vector3(lead.x, -150.0, lead.z)
	_aim_tether()


func carry_at_tip(view: Node3D) -> void:
	# Keep the visual on the tilting rock, separate from the moving anchor body.
	view.position = TIP_LOCAL
	landmark.add_child(view)


func tip_point() -> Vector3:
	return landmark.global_transform * TIP_LOCAL


func grip_point() -> Vector3:
	if _has_hand():
		return warden.global_transform * GRIP
	return landmark.global_transform * (TIP_LOCAL + Vector3.DOWN * TETHER_LENGTH)


func _aim_tether() -> void:
	if tether == null or not is_instance_valid(landmark) or not landmark.is_inside_tree():
		return
	var top := tip_point()
	var span := top - grip_point()
	if span.length() < 0.01:
		return
	var y := span / TETHER_LENGTH
	var side := y.cross(Vector3.FORWARD if absf(y.normalized().dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var front := side.cross(y.normalized()).normalized()
	tether.global_transform = Transform3D(Basis(side * TETHER_GIRTH, y, front * TETHER_GIRTH), top)


func _has_hand() -> bool:
	return warden != null and is_instance_valid(warden) and warden.is_inside_tree() \
		and not (warden.has_method("is_dead") and warden.is_dead())


func _driver():
	if not _has_hand():
		return null
	var driver = warden.get("mount_driver")
	return driver if driver != null and "island_tilt_deg" in driver else null


static func find_hand(tree: SceneTree, pivot: Vector3) -> Node3D:
	if tree == null:
		return null
	var best: Node3D = null
	var best_d := INF
	for node in tree.get_nodes_in_group(Augments.ANCHOR_GROUP):
		if not node is Node3D or str(node.get("mounting")) != MOUNTING:
			continue
		var driver = node.get("mount_driver")
		if driver == null or not "island_tilt_deg" in driver:
			continue
		var at: Vector3 = (node as Node3D).global_position
		var d := Vector2(at.x - pivot.x, at.z - pivot.z).length()
		if d < best_d:
			best_d = d
			best = node
	return best


# Where a point of the mountain is now that was here while it hung upright. While the park is taken down the mountain
# can go first: then the point stays where it was.
func carried(at: Vector3) -> Vector3:
	if not is_instance_valid(landmark):
		return at
	return landmark.get_global_transform_interpolated() * (rest.affine_inverse() * at)


# The same in this tick, for what is reckoned and not drawn.
func stands(at: Vector3) -> Vector3:
	if not is_instance_valid(landmark):
		return at
	return landmark.global_transform * (rest.affine_inverse() * at)


# It hangs from its Warden again, throws its shade, and the ball passes through its tip.
func _hold_up() -> void:
	if tether != null:
		tether.visible = true
		_aim_tether()
	if not _clear_view:
		_clear_view = true
		ClearViewProps.mark(landmark, {}, 10.0)
	# A soft footprint follows the island. A decal projects down onto the bowl,
	# including its uneven parts, without putting a surface under a rolling ball.
	_shade = Decal.new()
	_shade.name = "IslandShade"
	var rim := GradientTexture2D.new()
	rim.fill = GradientTexture2D.FILL_RADIAL
	rim.fill_from = Vector2(0.5, 0.5)
	rim.fill_to = Vector2(1.0, 0.5)
	rim.gradient = Gradient.new()
	rim.gradient.offsets = PackedFloat32Array([0.0, 0.9, 1.0])
	rim.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	_shade.texture_albedo = rim
	_shade.modulate = Color(0.065, 0.085, 0.16, SHADE_ALPHA)
	_shade.size = Vector3(230, 74, 200)
	_shade.top_level = true
	landmark.add_child(_shade)
	_shade.global_position = rest.origin + Vector3.DOWN * 150.0
	_stamp = Decal.new()
	_stamp.name = "StampShadow"
	_stamp.texture_albedo = rim
	_stamp.top_level = true
	_stamp.visible = false
	landmark.add_child(_stamp)
	if tip != null:
		tip.collision_layer = Augments.WORLD_MASK
		_passer = _pilot.body()
		# Once only: a second fight in the same park still finds it, and what is added twice is not gone when taken away once.
		if not tip in _passer.get_collision_exceptions():
			_passer.add_collision_exception_with(tip)


# Dust and grit run off the keel when the mountain jerks.
func shed_dust() -> void:
	if not is_instance_valid(_dust):
		_dust = _keel_dust()
		landmark.add_child(_dust)
		_dust.position = TIP_LOCAL + Vector3.UP * 16.0
	_dust.restart()
	_dust.emitting = true


static func _dust_look() -> StandardMaterial3D:
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	puff.gradient = Gradient.new()
	puff.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	puff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var look := StandardMaterial3D.new()
	look.albedo_texture = puff
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Without this every puff is one metre wide, whatever its scale.
	look.billboard_keep_scale = true
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 3.0
	# None of it is drawn close to the lens.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 10.0
	look.distance_fade_max_distance = 24.0
	return look


static func _keel_dust() -> CPUParticles3D:
	var card := QuadMesh.new()
	card.material = _dust_look()
	var dust := CPUParticles3D.new()
	dust.name = "KeelDust"
	dust.mesh = card
	dust.one_shot = true
	dust.emitting = false
	dust.explosiveness = 0.72
	dust.amount = 44
	dust.lifetime = 3.2
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(17, 15, 17)
	dust.direction = Vector3.DOWN
	dust.spread = 24.0
	dust.initial_velocity_min = 3.0
	dust.initial_velocity_max = 13.0
	dust.gravity = Vector3.DOWN * 7.0
	dust.scale_amount_min = 6.0
	dust.scale_amount_max = 15.0
	dust.color_ramp = Gradient.new()
	dust.color_ramp.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	dust.color_ramp.colors = PackedColorArray([Color(STONE_DUST, 0.0), Color(STONE_DUST, 0.4), Color(STONE_DUST, 0.0)])
	return dust


func stamp_shadow(point: Vector3, radius: float, progress: float) -> void:
	_stamp.global_position = point
	_stamp.visible = progress < 1.0
	var span := radius * lerpf(4.0, 2.0, progress)
	_stamp.size = Vector3(span, 16.0, span)
	_stamp.modulate = Color(0.035, 0.045, 0.09, lerpf(0.12, 0.82, progress))


func _let_go() -> void:
	if is_instance_valid(_stamp):
		_stamp.visible = false
	if tether != null:
		tether.visible = false
	if tip != null:
		tip.collision_layer = 0


# From the last blow until the mountain stands, the sight belongs to the pilot.
func coming_down() -> bool:
	return state() == FALLING


func _land(delta: float) -> void:
	_release += delta
	_follow(delta)
	if not is_instance_valid(_wave) and not _down and _start >= 0.0 and _release >= SETTLES_S:
		_lay_wave()
	elif _rock == null and not _down and _start >= 0.0 and _release >= ROCK_MADE_S:
		_make_rock()
	if _start < 0.0:
		_hang()
		if _release < _hush:
			return
		_start = _release
		_from = landmark.transform
		var ball: Vector3 = _pilot.shown_position()
		var ahead := (_place() - ball).slide(Vector3.UP).normalized()
		_shade_from = ball - ahead * 190.0
	var t := minf(1.0, (_release - _start) / LIFT_TIME)
	if is_instance_valid(_shade):
		# Its shade comes first, from behind the ball and over it, and waits where the tip will stand.
		var ground_at := _place()
		ground_at.y = rest.origin.y - 150.0
		_shade_from.y = ground_at.y
		_shade.global_position = _shade_from.lerp(ground_at, smoothstep(0.0, 0.7, t))
		_shade.modulate.a = SHADE_ALPHA * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.8, 1.0, t))
		if t >= 1.0:
			_shade.queue_free()
	var end := rest
	end.origin = _place()
	# It swings out over the ball, falls faster and faster, and rocks once past level on the way.
	var place := _from.origin.lerp(end.origin, 1.0 - (1.0 - t) * (1.0 - t))
	place.y = lerpf(_from.origin.y, end.origin.y + STUCK_M, pow(t, 2.4)) - STUCK_M * (1.0 - pow(1.0 - _bored(), SINKS_SLOWER))
	var level := 1.0 - exp(-2.2 * t) * cos(1.5 * PI * t)
	var lean := Quaternion(rest.basis.orthonormalized().inverse() * _from.basis.orthonormalized())
	var left := Basis(lean.get_axis(), lean.get_angle() * (1.0 - level)) if lean.get_angle() > 0.001 and t < 1.0 else Basis.IDENTITY
	landmark.transform = Transform3D(rest.basis * left, place)
	tilt_deg = rad_to_deg(landmark.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion()))
	sink = rest.origin.y - landmark.position.y
	if t < 1.0:
		return
	if not _down:
		_strike()
	elif tip != null and not tip.global_transform.is_equal_approx(landmark.global_transform):
		tip.global_transform = landmark.global_transform
	_raise(delta)


# How far the tip is in the ground: 0 when it strikes, 1 when it stays.
func _bored() -> float:
	return clampf((_release - _start - LIFT_TIME) / SINKS_S, 0.0, 1.0)


# The tip goes in: dust and stones fly, and it stands.
func _strike() -> void:
	_down = true
	var foot := _foot()
	_blow(foot + Vector3.UP * 2.0, Vector3(8, 1, 8), 20.0)
	var stones := _stones()
	landmark.add_child(stones)
	stones.global_position = foot + Vector3.UP
	stones.emitting = true
	_litter.append(stones)
	if is_instance_valid(_wave):
		_wave.roll(_pilot)
	if _pilot.has_signal("shockwave"):
		_pilot.shockwave.emit(foot, LAND_SHAKE)
	if tip != null:
		tip.global_transform = landmark.global_transform
	for body in _under:
		if is_instance_valid(body):
			body.queue_free()
	_under.clear()
	if _pilot.events != null:
		_pilot.events.world_fact.emit(LANDED_FACT, foot)


# Made ready while the mountain still comes down, so that the blow itself has nothing to build.
func _lay_wave() -> void:
	_wave = LandingWave.new()
	landmark.add_child(_wave)
	_litter.append(_wave)
	_wave.lay(_foot(), rest.origin + Vector3.BACK * GATES_AT, _ground, STONE_DUST, _chip())


# Never puts a new surface under or into a rolling ball: as long as one is in the way, the ground stays as it is.
# The tip stands beside the road and does not wait for it.
func _raise(delta: float) -> void:
	_harden()
	if _road == null:
		if not _road_is_clear():
			return
		_blow(_lay_road(), Vector3(HEAP_REACH.y, 1, HEAP_REACH.y) if _free else Vector3(ROAD_EDGE_M, 1, ROAD_RUN_M * 0.7), 9.0)
	# The plate takes its new seat once, where the dust is thickest and the rock is still under the ground.
	if _rising < RESEAT_S and _rising + delta >= RESEAT_S:
		_ground.surface_moved()
	_rising += delta
	(_road.get_node("Rock") as Node3D).position.y = -RISE_FROM_M * (1.0 - smoothstep(RISE_S.x, RISE_S.y, _rising))
	if _rising >= RISE_S.y and _is_solid():
		set_physics_process(false)


# The rock stops a ball from the moment none is in the room it stands in, so that none is ever shut in.
func _harden() -> void:
	if _is_solid() or _bored() < 1.0 or not _tip_is_clear():
		return
	if is_instance_valid(_passer):
		_passer.remove_collision_exception_with(tip)
	tip.collision_layer = Augments.WORLD_MASK


func _is_solid() -> bool:
	return tip == null or tip.collision_layer != 0


func _tip_is_clear() -> bool:
	var off: Vector3 = _pilot.shown_position() - tip_point()
	return off.slide(Vector3.UP).length() >= off.y * TIP_WIDENS + TIP_ROOM_M


func _road_is_clear() -> bool:
	var p: Vector3 = _pilot.shown_position()
	if _free:
		return (p - _seat).slide(Vector3.UP).length() >= HEAP_ROOM_M
	var from := _seat.z - ROAD_RUN_M - 2.0
	return absf(p.x - rest.origin.x) >= ASIDE_M + HEAP_REACH.y + 2.0 or p.z <= from or p.z >= rest.origin.z + GATES_AT + 2.0


# Is the rock made that comes up when the mountain lands?
func rock_ready() -> bool:
	return is_instance_valid(_rock) or has_road()


# The road's highest point. Where no road leads by it is where the tip goes in.
func _crest() -> Vector3:
	if _free:
		return _foot()
	return Vector3(rest.origin.x, _ground.height(rest.origin.x, _seat.z) + ROAD_RISE_M, _seat.z)


# Where no road leads by there is only the heap round the tip.
func _make_rock() -> void:
	if _free:
		_rock = build_heap(_crest(), _off_the_way(), _ground)
	else:
		_rock = build_road(_crest(), _foot(), _ground, rest.origin.z + GATES_AT - _seat.z)


# Returns the highest point of what it lays.
func _lay_road() -> Vector3:
	if _rock == null:
		_make_rock()
	_road = _rock
	_rock = null
	# Beside the mountain and not under it: it is ground, and the story plate that lay here is lifted onto it.
	landmark.get_parent().add_child(_road)
	_road.global_transform = Transform3D.IDENTITY
	return _crest()


# From the tip straight away from the line the ball rolls along, so that nothing leans towards that line.
func _off_the_way() -> Vector3:
	var v: Vector3 = _pilot.state.velocity.slide(Vector3.UP)
	var left := maxf(0.0, _start + LIFT_TIME - _release) if not _down else 0.0
	var off := (_seat - Landing.ball_then(_pilot.shown_position(), v, left)).slide(Vector3.UP)
	var beside := off.slide(v.normalized()) if v.length() > Landing.ROLLS_MPS else off
	# One that rolls straight at the heap finds them all behind it.
	return (beside if beside.length() > HEAP_REACH.y else off).normalized()


# The ground where the tip goes in.
func _foot() -> Vector3:
	return Vector3(_seat.x, _ground.height(_seat.x, _seat.z), _seat.z)


# Where the mountain stands in the end.
func _place() -> Vector3:
	return _foot() + Vector3.DOWN * (STUCK_M + TIP_LOCAL.y)


# The Warden still falls and the mountain rocks on. Then it only sways.
func _hang() -> void:
	if _has_hand():
		pose(_driver())
		_from = landmark.transform
	else:
		var sway := deg_to_rad(SWAY_DEG) * sin(1.4 * _release)
		landmark.transform = Transform3D(Basis(Vector3.RIGHT, sway) * _from.basis, _from.origin)
	if is_instance_valid(_shade):
		_shade.modulate.a = SHADE_ALPHA * (1.0 - smoothstep(0.0, _hush, _release))


# Where the last blow throws the Warden, and where the mountain he held comes down on him.
func grave() -> Vector3:
	return _foot()


# Whoever lies there goes under when it comes down.
func bury(body: Node3D) -> void:
	if body != null and _down:
		body.queue_free()
	elif body != null:
		_under.append(body)


# The place goes with the ball and with where its pilot looks, until the Warden lies.
func _follow(delta: float) -> void:
	if _down or _release >= SETTLES_S:
		return
	_asks -= delta
	if _release < FOLLOWS_S and _asks <= 0.0:
		_asks = ASKS_EVERY_S
		_ask_place()
	_seat = _seat.move_toward(_wish, _seat.distance_to(_wish) * minf(1.0, delta / maxf(SETTLES_S - _release, delta)) * GOES_WITH)


func _ask_place() -> void:
	var ball: Vector3 = _pilot.shown_position()
	var v: Vector3 = _pilot.state.velocity
	var lens := get_viewport().get_camera_3d()
	var look := -lens.global_basis.z.slide(Vector3.UP).normalized() if lens != null else Vector3.ZERO
	var sees := Landing.SEES_DEG
	if lens != null:
		var seen := get_viewport().get_visible_rect().size
		sees = rad_to_deg(atan(tan(deg_to_rad(lens.fov) * 0.5) * seen.x / maxf(seen.y, 1.0))) - INSIDE_DEG
		if _look != Vector3.ZERO:
			_turns = lerpf(_turns, _look.signed_angle_to(look, Vector3.UP) / ASKS_EVERY_S, 0.5)
		_look = look
	var was := _wish if _free else Vector3.INF
	_hush = maxf(HUSH_S, _release) if _start < 0.0 else _start
	var found: Dictionary = Landing.choose(ball, v, look, _hush + LIFT_TIME - _release, rest.origin, was, _turns, sees)
	if not found.good and _start < 0.0:
		var sooner := maxf(HUSH_LEAST_S, _release)
		var early: Dictionary = Landing.choose(ball, v, look, sooner + LIFT_TIME - _release, rest.origin, was, _turns, sees)
		# When nothing fits either way, sooner is better too: the ball is not gone so far.
		found = early
		_hush = sooner
	_wish = found.at
	_free = not found.road


# A road of broken rock over `crest`, and the heap round the tip that stands at `foot`. `beyond` is how far it runs on
# behind the crest.
static func build_road(crest: Vector3, foot: Vector3, ground, beyond := 60.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "KeelRoad"
	body.collision_layer = Augments.WORLD_MASK
	body.collision_mask = 0
	var reach := ceili((ASIDE_M + HEAP_REACH.y) / 2.0) * 2
	var stations := range(-ceili(ROAD_RUN_M / 2.0), ceili(beyond / 2.0) + 1)
	var lanes := range(-reach, reach + 1, 2)
	var samples := PackedVector2Array()
	for i in stations:
		for x in lanes:
			samples.append(Vector2(crest.x + x, crest.z + i * 2.0))
	var heights: PackedFloat64Array = ground.heights(samples)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Every face for itself: the rock is broken.
	surface.set_smooth_group(-1)
	var prev := PackedVector3Array()
	var start := 0
	for i in stations:
		var z: float = 2.0 * i
		var rise := 1.0 - smoothstep(0.0, ROAD_RUN_M if z < 0.0 else beyond, absf(z))
		var row := PackedVector3Array()
		var level := lerpf(heights[start + lanes.find(0)] - 0.25, crest.y, rise)
		for x in lanes:
			var at := Vector2(crest.x + x, crest.z + z)
			var buried := heights[start + row.size()] - 0.25
			# A level running surface across the full centre. A crown here rolls the ball off the road even with straight input.
			var bank := 1.0 - smoothstep(ROAD_LANE_M, ROAD_EDGE_M, absf(x))
			var heap := 1.0 - smoothstep(HEAP_REACH.x, HEAP_REACH.y, at.distance_to(Vector2(foot.x, foot.z)))
			var broken := fposmod(sin(at.x * 12.9898 + at.y * 78.233) * 43758.5453, 1.0) - 0.5
			var rough := maxf(1.3 * rise * bank * smoothstep(ROAD_LANE_M, ROAD_LANE_M + 4.0, absf(x)), 2.2 * heap * (1.0 - heap))
			row.append(Vector3(at.x, maxf(lerpf(buried, level, bank), buried + HEAP_M * heap) + broken * rough, at.y))
		if not prev.is_empty():
			for j in range(row.size() - 1):
				for vertex in [prev[j], prev[j + 1], row[j], row[j], prev[j + 1], row[j + 1]]:
					surface.add_vertex(vertex)
		prev = row
		start += lanes.size()
	surface.generate_normals()
	var road := MeshInstance3D.new()
	road.name = "Rock"
	road.mesh = surface.commit()
	road.material_override = _granite()
	body.add_child(road)
	var shape := CollisionShape3D.new()
	shape.shape = road.mesh.create_trimesh_shape()
	body.add_child(shape)
	_lean_slabs(body, road, foot, Vector3(signf(foot.x - crest.x), 0.0, 0.0), ground)
	return body


# Where no road leads by there is only the heap of what the tip broke, close round it. All round it the ground stays bare.
static func build_heap(foot: Vector3, away: Vector3, ground) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "KeelRoad"
	body.collision_layer = Augments.WORLD_MASK
	body.collision_mask = 0
	var steps := range(-ceili(HEAP_REACH.y / HEAP_CELL_M) - 1, ceili(HEAP_REACH.y / HEAP_CELL_M) + 2)
	var samples := PackedVector2Array()
	for i in steps:
		for k in steps:
			samples.append(Vector2(foot.x + k * HEAP_CELL_M, foot.z + i * HEAP_CELL_M))
	var heights: PackedFloat64Array = ground.heights(samples)
	var corners := PackedVector3Array()
	for i in samples.size():
		var heap := 1.0 - smoothstep(HEAP_REACH.x, HEAP_REACH.y, samples[i].distance_to(Vector2(foot.x, foot.z)))
		var broken := fposmod(sin(samples[i].x * 12.9898 + samples[i].y * 78.233) * 43758.5453, 1.0) - 0.5
		corners.append(Vector3(samples[i].x, heights[i] - HEAP_UNDER_M + HEAP_M * heap + broken * 2.2 * heap * (1.0 - heap), samples[i].y))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in steps.size() - 1:
		for k in steps.size() - 1:
			var j := i * steps.size() + k
			var cell := [j, j + 1, j + steps.size(), j + steps.size(), j + 1, j + steps.size() + 1]
			if cell.any(func(n: int) -> bool: return corners[n].y > heights[n] - HEAP_UNDER_M + 0.01):
				for n: int in cell:
					surface.add_vertex(corners[n])
	surface.generate_normals()
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	rock.mesh = surface.commit()
	rock.material_override = _granite()
	body.add_child(rock)
	var shape := CollisionShape3D.new()
	shape.shape = rock.mesh.create_trimesh_shape()
	body.add_child(shape)
	_lean_slabs(body, rock, foot, away, ground)
	return body


# They come up with the road and are as solid as they look. The outer edge of each lies in the ground, so that a ball
# rolls up on it. Below what hangs over they reach down into the ground, so that it never rolls under one either.
# They lean on the side that looks `away`: from the road, or from the ball that comes.
static func _lean_slabs(body: StaticBody3D, road: Node3D, foot: Vector3, away: Vector3, ground) -> void:
	var turned := Basis(Vector3.UP, Vector3.RIGHT.signed_angle_to(away, Vector3.UP) if away.length() > 0.5 else 0.0)
	for stone: Dictionary in _stones_of():
		var edge: Vector3 = foot + turned * (stone["edge"] as Vector3)
		var heap := 1.0 - smoothstep(HEAP_REACH.x, HEAP_REACH.y, Vector2(edge.x - foot.x, edge.z - foot.z).length())
		edge.y = ground.height(edge.x, edge.z) + HEAP_M * heap - LEAN_BURIED_M
		var faces: PackedVector3Array = Transform3D(turned, edge) * (stone["faces"] as PackedVector3Array)
		var normals: PackedVector3Array = Transform3D(turned, Vector3.ZERO) * (stone["normals"] as PackedVector3Array)
		var rim: PackedVector3Array = Transform3D(turned, edge) * (stone["rim"] as PackedVector3Array)
		for k in range(0, rim.size(), 2):
			var from := rim[k]
			var to := rim[k + 1]
			var low_from := Vector3(from.x, minf(from.y, ground.height(from.x, from.z) - LEAN_BURIED_M), from.z)
			var low_to := Vector3(to.x, minf(to.y, ground.height(to.x, to.z) - LEAN_BURIED_M), to.z)
			faces.append_array([to, from, low_from, to, low_from, low_to])
			var outward := (to - from).cross(Vector3.UP).normalized() * -1.0
			normals.append_array([outward, outward, outward, outward, outward, outward])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		arrays[Mesh.ARRAY_NORMAL] = normals
		var slab := MeshInstance3D.new()
		slab.name = "Slab"
		slab.mesh = ArrayMesh.new()
		(slab.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		slab.material_override = _granite()
		road.add_child(slab, true)
		var solid := CollisionShape3D.new()
		var hull := ConcavePolygonShape3D.new()
		hull.set_faces(faces)
		solid.shape = hull
		solid.name = "SlabSolid"
		body.add_child(solid, true)


# The leaning stones for a tip whose far side is to the right, each seen from the middle of its outer edge: the faces that
# look up, and their rim, two corners for each edge. Cut once, so that the blow itself has little to build.
static func _stones_of() -> Array:
	if _cut.is_empty():
		_cut.assign(LEANING.map(func(row: Array) -> Dictionary: return _cut_stone(row, 1.0)))
	return _cut


static func _cut_stone(row: Array, side: float) -> Dictionary:
	var scene: Node = load(SLABS[row[0]]).instantiate()
	var mesh: Mesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
	scene.free()
	var out := Vector3(side, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(row[2]))
	var steep := deg_to_rad(row[3])
	var box := mesh.get_aabb()
	var down := (out * cos(steep) + Vector3.DOWN * sin(steep)).normalized()
	var face := out * sin(steep) + Vector3.UP * cos(steep)
	var place := Transform3D(Basis(face.cross(down), face, down).scaled(Vector3.ONE * row[1]), Vector3.ZERO)
	var middle := box.get_center()
	place.origin = -(place.basis * Vector3(middle.x, middle.y, box.end.z))
	var all := place * mesh.get_faces()
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var open := {}
	for k in range(0, all.size(), 3):
		var normal := (all[k + 2] - all[k]).cross(all[k + 1] - all[k]).normalized()
		if normal.y <= 0.0:
			continue
		for i in 3:
			var from := all[k + i]
			var to := all[k + (i + 1) % 3]
			faces.append(from)
			normals.append(normal)
			# An edge that two of these faces share is inside, not on the rim.
			var a := from.snappedf(WELD_M)
			var b := to.snappedf(WELD_M)
			if not open.erase([b, a]):
				open[[a, b]] = PackedVector3Array([from, to])
	var rim := PackedVector3Array()
	for edge: PackedVector3Array in open.values():
		rim.append_array(edge)
	return {"edge": out * (LEAN_AT_M + box.size.z * 0.5 * row[1] * cos(steep)), "faces": faces, "normals": normals, "rim": rim}


# The mountain's own rock, freshly broken.
static func _granite() -> ShaderMaterial:
	var rock := ShaderMaterial.new()
	rock.shader = Granite
	return rock


# A burst of dust that hides what comes up in it, and is thin again before a ball gets there.
func _blow(at: Vector3, spread: Vector3, speed: float) -> void:
	var dust := _keel_dust()
	dust.name = "BlowDust"
	dust.amount = 80
	dust.lifetime = 2.4
	dust.explosiveness = 0.94
	dust.emission_box_extents = spread
	dust.direction = Vector3.UP
	dust.spread = 88.0
	dust.initial_velocity_min = speed * 0.3
	dust.initial_velocity_max = speed
	dust.damping_min = speed * 0.4
	dust.damping_max = speed * 0.7
	dust.gravity = Vector3.DOWN * 5.0
	dust.scale_amount_min = 9.0
	dust.scale_amount_max = 20.0
	var ramp := Gradient.new()
	# The blow itself is seen for half a second. Then the dust closes over it.
	ramp.offsets = PackedFloat32Array([0.0, 0.14, 0.34, 1.0])
	ramp.colors = PackedColorArray([Color(STONE_DUST, 0.0), Color(STONE_DUST, 0.12), Color(STONE_DUST, 0.7), Color(STONE_DUST, 0.0)])
	dust.color_ramp = ramp
	landmark.add_child(dust)
	_litter.append(dust)
	dust.global_position = at
	dust.emitting = true


static func _chip() -> Mesh:
	# One angular chip, every face for itself.
	var chip := SurfaceTool.new()
	chip.begin(Mesh.PRIMITIVE_TRIANGLES)
	chip.set_smooth_group(-1)
	var top := Vector3(0.12, 0.42, -0.05)
	var low := Vector3(-0.1, -0.3, 0.08)
	var belt := [Vector3(0.62, 0.05, 0.1), Vector3(0.05, -0.08, 0.5), Vector3(-0.55, 0.12, 0.16), Vector3(-0.12, 0.02, -0.46)]
	for i in belt.size():
		var next: Vector3 = belt[(i + 1) % belt.size()]
		for vertex: Vector3 in [top, belt[i], next, low, next, belt[i]]:
			chip.add_vertex(vertex)
	chip.generate_normals()
	var stone := chip.commit()
	var dark := _granite()
	dark.set_shader_parameter("pale", 0.5)
	stone.surface_set_material(0, dark)
	return stone


static func _stones() -> CPUParticles3D:
	var stones := CPUParticles3D.new()
	stones.name = "BlowStones"
	stones.mesh = _chip()
	stones.one_shot = true
	stones.emitting = false
	stones.explosiveness = 1.0
	stones.amount = 18
	stones.lifetime = 1.9
	stones.local_coords = false
	stones.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	stones.emission_sphere_radius = 5.0
	stones.direction = Vector3.UP
	stones.spread = 52.0
	stones.initial_velocity_min = 9.0
	stones.initial_velocity_max = 24.0
	stones.gravity = Vector3.DOWN * 26.0
	stones.scale_amount_min = 1.0
	stones.scale_amount_max = 2.8
	stones.angle_max = 360.0
	return stones
