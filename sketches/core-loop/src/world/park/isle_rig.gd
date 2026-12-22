extends Node


const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Augments := preload("res://src/movement/augments.gd")
const Granite := preload("res://assets/park/highdraft_wall.gdshader")

const TETHER := "tether"
const TETHER_LENGTH := 13.0
const TETHER_GIRTH := 2.0
const GRIP := Vector3(0.0, 3.0, 0.0)
const TIP_LOCAL := Vector3(0.0, -118.0, 0.0)
const MOUNTING := "under_island"
const SEEK_EVERY := 0.5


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
var _road: StaticBody3D
var _shade: Decal
var _stamp: Decal
var _dust: CPUParticles3D
var _down := false
var _start := -1.0
var _crest := CREST_NEAR
var _shade_from := Vector3.ZERO
const SHADE_REACH := 300.0
# The tip comes down in front of the ball: on the way to the gates, so far from them that a road still fits.
const CREST_NEAR := 80.0
const CREST_FAR := 116.0
const GATES_AT := 146.0
const IN_FRONT_M := 50.0
# After the last blow nothing happens for so long. Then the mountain swings level and comes down in so long.
const HUSH_S := 1.1
const LIFT_TIME := 2.5
# A pilot who rolls another way sees nothing of it, so it hangs there until the ball turns towards the road, but not for ever.
const PATIENCE_S := 8.0
const SEEN_FROM := Vector2(45.0, 230.0)
const SEEN_WITHIN := 0.72
const SWAY_DEG := 1.6
const SHADE_ALPHA := 0.6
const LANDED := "isle_landed"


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


func _ready() -> void:
	add_to_group("island_rig")
	if tip != null:
		tip.global_transform = landmark.global_transform
		tip._was = tip.global_transform
	_aim_tether()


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
		return warden.global_position + GRIP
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


func tie_point(top: Vector3) -> Vector3:
	return landmark.global_transform * ((top - rest.origin).slide(Vector3.UP) * 0.68 + Vector3.DOWN * 23.0)


func allow_passage(body: PhysicsBody3D) -> void:
	ClearViewProps.mark(landmark, 10.0)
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
		body.add_collision_exception_with(tip)


# Dust and grit run off the keel when the mountain jerks.
func shed_dust() -> void:
	if not is_instance_valid(_dust):
		_dust = _keel_dust()
		landmark.add_child(_dust)
		_dust.position = TIP_LOCAL + Vector3.UP * 16.0
	_dust.restart()
	_dust.emitting = true


static func _keel_dust() -> CPUParticles3D:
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
	# None of it is drawn close to the lens.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 10.0
	look.distance_fade_max_distance = 24.0
	var card := QuadMesh.new()
	card.material = look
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
	dust.color_ramp.colors = PackedColorArray([Color(0.86, 0.82, 0.74, 0.0), Color(0.86, 0.82, 0.74, 0.5), Color(0.86, 0.82, 0.74, 0.0)])
	return dust


func stamp_shadow(point: Vector3, radius: float, progress: float) -> void:
	_stamp.global_position = point
	_stamp.visible = progress < 1.0
	var span := radius * lerpf(4.0, 2.0, progress)
	_stamp.size = Vector3(span, 16.0, span)
	_stamp.modulate = Color(0.035, 0.045, 0.09, lerpf(0.12, 0.82, progress))


func detach_hand() -> void:
	if is_instance_valid(_stamp):
		_stamp.visible = false
	if tether != null:
		tether.visible = false
	if tip != null:
		tip.collision_layer = 0


# The last blow has fallen: from here on nobody holds the mountain.
func settle(terrain, player) -> void:
	_release = 0.0
	_from = landmark.transform
	_ground = terrain
	_pilot = player


func _land(delta: float) -> void:
	_release += delta
	if _start < 0.0:
		_hang()
		if _release < HUSH_S or not _seen_coming():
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
	place.y = lerpf(_from.origin.y, end.origin.y, pow(t, 2.4))
	var level := 1.0 - exp(-2.2 * t) * cos(1.5 * PI * t)
	var lean := Quaternion(rest.basis.orthonormalized().inverse() * _from.basis.orthonormalized())
	var left := Basis(lean.get_axis(), lean.get_angle() * (1.0 - level)) if lean.get_angle() > 0.001 and t < 1.0 else Basis.IDENTITY
	landmark.transform = Transform3D(rest.basis * left, place)
	tilt_deg = rad_to_deg(landmark.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion()))
	sink = rest.origin.y - landmark.position.y
	if t < 1.0:
		return
	if not _down:
		_down = true
		shed_dust()
		if _pilot.events != null:
			_pilot.events.world_fact.emit(LANDED, tip_point())
	# Never materialise a new collision surface through a rolling ball.
	var p: Vector3 = _pilot.shown_position()
	if absf(p.x - tip_point().x) < 24.0 and absf(p.z - tip_point().z) < 30.0 and p.y < tip_point().y + 2.0:
		return
	_road = build_road(tip_point(), _ground, p, GATES_AT - _crest)
	landmark.add_child(_road)
	_road.top_level = true
	_road.global_transform = Transform3D.IDENTITY
	set_physics_process(false)


# Where the mountain stands in the end.
func _place() -> Vector3:
	var at := rest.origin + Vector3.BACK * _crest
	at.y = _ground.height(at.x, at.z) + 6.0 - TIP_LOCAL.y
	return at


# The Warden still falls and the mountain rocks on. Then it only sways.
func _hang() -> void:
	if _has_hand():
		pose(_driver())
		_from = landmark.transform
	else:
		var sway := deg_to_rad(SWAY_DEG) * sin(1.4 * _release)
		landmark.transform = Transform3D(Basis(Vector3.RIGHT, sway) * _from.basis, _from.origin)
	if is_instance_valid(_shade):
		_shade.modulate.a = SHADE_ALPHA * (1.0 - smoothstep(0.0, HUSH_S, _release))


# Would the ball have the tip well in front of it when it comes down? Then the crest is chosen for it.
func _seen_coming() -> bool:
	var ball: Vector3 = _pilot.shown_position()
	var way: Vector3 = _pilot.state.velocity.slide(Vector3.UP)
	var there := ball + way * LIFT_TIME
	_crest = clampf(there.z + IN_FRONT_M - rest.origin.z, CREST_NEAR, CREST_FAR)
	if _release > PATIENCE_S:
		return true
	var gap := (_place() - there).slide(Vector3.UP)
	return gap.length() > SEEN_FROM.x * 0.8 and gap.length() < SEEN_FROM.y and way.length() > 4.0 \
		and way.normalized().dot((_place() - ball).slide(Vector3.UP).normalized()) > SEEN_WITHIN


# `beyond` is how far the road runs on behind the crest.
static func build_road(crest: Vector3, ground, pilot: Vector3, beyond := 60.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "KeelRoad"
	body.collision_layer = Augments.WORLD_MASK
	body.collision_mask = 0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations := range(-33, ceili(beyond / 4.0) + 1)
	var lanes := range(-24, 25, 2)
	var samples := PackedVector2Array()
	for i in stations:
		for x in lanes:
			samples.append(Vector2(crest.x + x, crest.z + i * 4.0))
	var heights: PackedFloat64Array = ground.heights(samples)
	var prev := PackedVector3Array()
	var start := 0
	for i in stations:
		var z: float = 4.0 * i
		var rise := 1.0 - smoothstep(0.0, 132.0 if z < 0.0 else beyond, absf(z))
		var row := PackedVector3Array()
		var middle := heights[start + lanes.find(0)]
		var clearance := 1.0
		if absf(pilot.x - crest.x) < 24.0 and pilot.y < crest.y + 2.0:
			clearance = smoothstep(5.0, 30.0, absf(crest.z + z - pilot.z))
		var level := lerpf(middle - 0.25, crest.y, rise * clearance)
		for x in lanes:
			var point := crest + Vector3(x, 0, z)
			var floor_y := heights[start + row.size()]
			# Keep a level running surface across the full centre. A crown
			# here rolls the pilot off the road even with straight input.
			var bank := 1.0 - smoothstep(10.0, 24.0, absf(x))
			point.y = lerpf(floor_y - 0.25, level, bank * clearance)
			row.append(point)
		if not prev.is_empty():
			for j in range(row.size() - 1):
				for vertex in [prev[j], prev[j + 1], row[j], row[j], prev[j + 1], row[j + 1]]:
					surface.add_vertex(vertex)
		prev = row
		start += lanes.size()
	surface.generate_normals()
	var road := MeshInstance3D.new()
	road.mesh = surface.commit()
	# The road is the mountain's own tip, so it is the same rock.
	var rock := ShaderMaterial.new()
	rock.shader = Granite
	road.material_override = rock
	body.add_child(road)
	var shape := CollisionShape3D.new()
	shape.shape = road.mesh.create_trimesh_shape()
	body.add_child(shape)
	return body
