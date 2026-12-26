extends Node3D

const CLIFF := "res://assets/textures/pbr/nb3_w3_cloud_stone_"
const ARC_S := 2.0
const SPANS := 18
const FlashGuard := preload("res://src/core/flash_guard.gd")
const CLIMB_S := 1.1
const CLIMB_UP_S := 0.35
# The glass in the torn sides of the spire: bright when it splits, soon down to embers, and then slowly cold.
const VEIN := preload("res://assets/park/crown_vein.tres")
const COOL_S := 6.0
const EMBER_S := 0.7
const EMBER := 0.4
const BOLT := Color(1.45, 2.0, 2.4)
const ION := Color("75e6ff")
const ARROW_OUT_M := 10.0
const ARROW_UP_M := 6.0
const CALL_OUT_M := 13.0
const CALL_UP_M := 19.0
const CALL_DOWN_M := 7.5
const CALL_SCALE := 1.9
const BEAM_FROM_M := 26.0
const BEAM_M := 90.0
# How a foot of the opened spire spreads, in its own metres: 0 is half way up, the lane's side is -4.
const FLARE_FROM_Y := -8.0
const FLARE_TO_Y := 17.0
const FLARE_IN_X := -12.0
const FLARE_OUT_X := 3.0
const FLARE_Z := 1.95
# The cup of a post stands this far below the middle of the hand that sits in it: his palm lies in its rim, and his
# fingers hang over it. A neck carries it from the tip of the stone, above the place where a hook takes the post.
const CUP_DOWN_M := 4.0
const NECK_M := 3.4
const NECK_TIP_M := 0.6
const NECK_TOP_M := 2.3
const NECK_BRONZE := Color(0.74, 0.68, 0.6)
# A hand this near opens a cup. An open cup waits until no ball is this near its middle before it closes.
const CUP_HAND_M := 10.0
const CUP_ROOM_M := 7.5
const CUP_MIDDLE_M := 2.0
# An empty cup is a bud: its ribs stand closed under a pointed cap, so a ball that comes down on it rolls off and never
# lies in it. It opens for the hand in this time. Heights and radii are in the cup's own metres.
const BUD_S := 0.2
const BUD_R := 3.2
const RIBS_FROM_Y := 1.0
const RIBS_FLARE := 0.97
# The closed ribs lean in by this much for each metre up, so the bud is narrow at the top and a ball is soon over its edge.
const BUD_LEAN := 0.5
const CAP_R := 2.1
const CAP_FROM_Y := 3.6
const CAP_HIGH_M := 3.2
const CAP_SIDES := 12
const CAP_TIP_M := 0.7
const CAGE := preload("res://assets/models/world_three/crown_perch_cage.glb")
const ARROW := preload("res://assets/models/world_three/crown_post_arrow.glb")
const LEFT := preload("res://assets/models/world_three/crown_spire_left.glb")
const RIGHT := preload("res://assets/models/world_three/crown_spire_right.glb")
const LEFT_BOLTS := preload("res://assets/models/world_three/crown_spire_left_detail1.glb")
const RIGHT_BOLTS := preload("res://assets/models/world_three/crown_spire_right_detail1.glb")

var _trail: Array[MeshInstance3D] = []
var _left := 0.0
var _climbing := false
var _crack: ShaderMaterial
var _glass: MeshInstance3D
var _lamps: Array[MeshInstance3D] = []
var _cups: Array[Node3D] = []
# The glowing tips of the caps, one for each lamp: a closed cup hides the lamp inside it.
var _tips: Array[MeshInstance3D] = []
# Seconds since the spire split.
var _torn := INF
var _lit := paint(ION)
var _dark := paint(Color("334558"))


# The cups stand on their posts from the start of the park. `hand_y` is the height of the hand's middle on a post.
func raise_posts(posts: Array[Vector3], hand_y: float) -> void:
	chill()
	for foot in posts:
		var cup := _part(CAGE, self)
		cup.global_position = Vector3(foot.x, hand_y - CUP_DOWN_M, foot.z)
		_lamps.append(cup.find_child("Lamp", true, false))
		var body := StaticBody3D.new()
		body.name = "Solid"
		body.collision_layer = 0
		var neck := _neck(cup)
		var bud := CollisionShape3D.new()
		bud.shape = _bud_shape()
		body.add_child(bud)
		_foldable(cup.find_child("Cage", true, false))
		var cap := _cap(neck.material_override)
		_tips.append(cap.get_node("Tip"))
		cup.add_child(cap)
		var stem := CollisionShape3D.new()
		stem.shape = neck.mesh.create_convex_shape()
		stem.position = neck.position
		body.add_child(stem)
		cup.add_child(neck)
		cup.add_child(body)
		_cups.append(cup)
		_fold(cup, 1.0)
	light_post(-1)


# The cage gets a second shape in which its ribs stand upright.
static func _foldable(cage: MeshInstance3D) -> void:
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("bud")
	for i in cage.mesh.get_surface_count():
		var arrays := cage.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
		for k in points.size():
			points[k] = _closed(points[k])
		var bud := []
		bud.resize(Mesh.ARRAY_MAX)
		bud[Mesh.ARRAY_VERTEX] = points
		bud[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		bud[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [bud])
		mesh.surface_set_material(i, cage.mesh.surface_get_material(i))
	var paints := range(cage.get_surface_override_material_count()).map(func(i): return cage.get_surface_override_material(i))
	cage.mesh = mesh
	for i in paints.size():
		cage.set_surface_override_material(i, paints[i])


static func _closed(at: Vector3) -> Vector3:
	var up := maxf(0.0, at.y - RIBS_FROM_Y)
	var share := (BUD_R - up * BUD_LEAN) / (BUD_R + up * RIBS_FLARE)
	return Vector3(at.x * share, at.y, at.z * share)


static func _cap(bronze: Material) -> Node3D:
	var cap := Node3D.new()
	cap.name = "Cap"
	cap.position.y = CAP_FROM_Y
	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	roof.mesh = _cone(CAP_R, 0.0, CAP_HIGH_M)
	roof.position.y = CAP_HIGH_M * 0.5
	roof.material_override = bronze
	cap.add_child(roof)
	var tip := MeshInstance3D.new()
	tip.name = "Tip"
	# Laid over the point of the roof.
	tip.mesh = _cone(CAP_TIP_M * CAP_R / CAP_HIGH_M + 0.05, 0.05, CAP_TIP_M)
	tip.position.y = CAP_HIGH_M - CAP_TIP_M * 0.5 + 0.05
	cap.add_child(tip)
	return cap


static func _cone(foot: float, top: float, high: float) -> CylinderMesh:
	var cone := CylinderMesh.new()
	cone.bottom_radius = foot
	cone.top_radius = top
	cone.height = high
	cone.radial_segments = CAP_SIDES
	cone.rings = 0
	return cone


static func _bud_shape() -> ConvexPolygonShape3D:
	var points := PackedVector3Array([Vector3.UP * (CAP_FROM_Y + CAP_HIGH_M)])
	for i in CAP_SIDES:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / CAP_SIDES)
		points.append(way * CAP_R + Vector3.UP * CAP_FROM_Y)
		points.append(way * BUD_R + Vector3.UP * RIBS_FROM_Y)
		points.append(way * BUD_R * 0.9)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


# 1 is the closed bud, 0 the open cup.
static func _fold(cup: Node3D, share: float) -> void:
	cup.set_meta("fold", share)
	(cup.find_child("Cage", true, false) as MeshInstance3D).set_blend_shape_value(0, share)
	var cap := cup.get_node("Cap") as Node3D
	cap.visible = share > 0.0
	cap.scale = Vector3.ONE * maxf(share, 0.01)


static func _neck(cup: Node3D) -> MeshInstance3D:
	var neck := MeshInstance3D.new()
	neck.name = "Neck"
	var horn := CylinderMesh.new()
	horn.top_radius = NECK_TOP_M
	horn.bottom_radius = NECK_TIP_M
	horn.height = NECK_M
	horn.radial_segments = 12
	horn.rings = 0
	neck.mesh = horn
	neck.position.y = 0.2 - NECK_M * 0.5
	# The cup's own bronze, darker, laid on without a seam.
	var bronze := (cup.find_child("Cage", true, false) as MeshInstance3D).get_surface_override_material(0).duplicate() as BaseMaterial3D
	bronze.albedo_color = NECK_BRONZE
	bronze.uv1_triplanar = true
	bronze.uv1_scale = Vector3.ONE * 0.5
	neck.material_override = bronze
	return neck


func has_posts() -> bool:
	return not _cups.is_empty()


# The cup of the post that goes over here, or null. It falls as the post does and never turns solid again.
func let_go(foot: Vector3) -> Node3D:
	for cup in _cups:
		if Vector2(cup.global_position.x - foot.x, cup.global_position.z - foot.z).length() < 1.0:
			(cup.get_node("Solid") as StaticBody3D).collision_layer = 0
			_cups.erase(cup)
			return cup
	return null


# An empty cup is closed and solid, whatever a ball does. Under the hand it is open and lets the ball and its hook through
# to him, and once he has left it closes only when no ball is in it.
func hold(hand: Vector3, ball: Vector3) -> void:
	for cup in _cups:
		var middle := cup.to_global(Vector3.UP * CUP_MIDDLE_M)
		var body := cup.get_node("Solid") as StaticBody3D
		if middle.distance_to(hand) <= CUP_HAND_M:
			body.collision_layer = 0
		elif middle.distance_to(ball) > CUP_ROOM_M:
			body.collision_layer = 1
		var fold := move_toward(cup.get_meta("fold"), float(body.collision_layer), get_physics_process_delta_time() / BUD_S)
		if fold != cup.get_meta("fold"):
			_fold(cup, fold)


# The lightning that jumps from post to post.
func string_links() -> void:
	light_post(0)
	var mesh := BoxMesh.new()
	var white := paint(BOLT)
	for i in SPANS:
		var link := MeshInstance3D.new()
		link.mesh = mesh
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		link.material_override = white if i % 3 else _lit
		add_child(link)
		link.visible = false
		_trail.append(link)


func jump(a: Vector3, b: Vector3, rise: float) -> void:
	_left = ARC_S
	_climbing = false
	var last := a
	var side := (b - a).normalized().cross(Vector3.UP)
	for i in SPANS:
		var t := float(i + 1) / SPANS
		var point := a.lerp(b, t) + Vector3.UP * rise * 4.0 * t * (1.0 - t)
		if i < SPANS - 1:
			point += side * (1.6 if i % 2 else -1.6) + Vector3.UP * sin(i * 4.0) * 2.3
		var segment := point - last
		var axis := Basis.looking_at(segment, Vector3.UP)
		var link := _trail[i]
		link.global_transform = Transform3D(axis.scaled_local(Vector3(0.65, 0.65, segment.length() + 0.4)), (point + last) * 0.5)
		link.show()
		last = point


# Keep the crack dark and ready for the last light.
func hold_crack(piece: MeshInstance3D) -> void:
	_glass = piece
	var light := piece.get_node_or_null("CrackLight")
	if light != null:
		_crack = light.take()


# The spire has just split: its torn sides glow and cool down.
func split() -> void:
	_torn = 0.0
	_warm(cooling(0.0))


func chill() -> void:
	_torn = INF
	_warm(0.0)


# How hot the glass still is, so long after the split.
static func cooling(age: float) -> float:
	if age < EMBER_S:
		return lerpf(1.0, EMBER, age / EMBER_S)
	return EMBER * clampf((COOL_S - age) / (COOL_S - EMBER_S), 0.0, 1.0)


func _warm(share: float) -> void:
	VEIN.set_shader_parameter("glow", FlashGuard.alpha(share))


# The last light: it runs up the crack in jags, link by link, and stays a moment.
func climb(from: Vector3, to: Vector3) -> void:
	_left = CLIMB_S
	_climbing = true
	var last := from
	for i in SPANS:
		var point := from.lerp(to, float(i + 1) / SPANS)
		if i < SPANS - 1:
			point.x += 1.8 if i % 2 else -1.8
		var segment := point - last
		var axis := Basis.looking_at(segment, Vector3.BACK)
		_trail[i].global_transform = Transform3D(axis.scaled_local(Vector3(1.5, 1.5, segment.length() + 0.8)), (point + last) * 0.5)
		_trail[i].hide()
		last = point


func step(delta: float) -> void:
	if _torn < COOL_S:
		_torn += delta
		_warm(cooling(_torn))
	if _left > 0.0:
		_left -= delta
		if _climbing:
			for i in SPANS:
				_trail[i].visible = CLIMB_S - _left >= CLIMB_UP_S * i / SPANS
			var rest := clampf(_left / CLIMB_S, 0.0, 1.0)
			_warm(maxf(rest, cooling(_torn)))
			if _crack != null:
				_crack.set_shader_parameter("light", Vector2(minf((CLIMB_S - _left) / CLIMB_UP_S, 1.0), FlashGuard.alpha(rest)))
			if _glass != null:
				# The halves have parted by then, and nothing holds the light any more.
				_glass.visible = _left > 0.0
			_climbing = _left > 0.0
		if _left <= 0.000001:
			for link in _trail:
				link.hide()


func light_post(post: int) -> void:
	for i in _lamps.size():
		_lamps[i].material_override = _lit if i == post else _dark
		_tips[i].material_override = _lamps[i].material_override


static func arrows(marker: Node3D, colour: Color, count := 4, out_m := ARROW_OUT_M) -> void:
	var bulbs := paint(colour)
	for i in count:
		var arrow := _part(ARROW, marker)
		arrow.rotation.y = i * TAU / count
		arrow.position = arrow.basis.z * out_m + Vector3.UP * ARROW_UP_M
		arrow.find_child("Bulbs", true, false).material_override = bulbs


static func tint(marker: Node3D, colour: Color) -> void:
	marker.get_child(0).find_child("Bulbs", true, false).material_override.albedo_color = colour


# The arrows of a post at rest, or big and stamping down to it: 0 is the top of the stroke, 1 its end.
static func stamp(marker: Node3D, stroke: float, big: bool) -> void:
	var down := ease(clampf(stroke, 0.0, 1.0), 3.0)
	for arrow: Node3D in marker.get_children():
		var out := Vector3(arrow.position.x, 0.0, arrow.position.z).normalized()
		arrow.position = out * (CALL_OUT_M if big else ARROW_OUT_M) + Vector3.UP * (lerpf(CALL_UP_M, CALL_DOWN_M, down) if big else ARROW_UP_M)
		arrow.scale = Vector3.ONE * (CALL_SCALE if big else 1.0)


# A pillar of light over the post, seen above the stone from anywhere on the summit.
static func beam() -> MeshInstance3D:
	var pillar := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = BEAM_M
	pillar.mesh = mesh
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillar.material_override = paint(ION)
	pillar.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pillar.visible = false
	return pillar


# The climb landmark keeps its narrow collider until the stone opens.
# Nest the matching cut edges together, then move the same shells onto the road bodies.
func stone(side: int, center: Vector3, foot := false) -> Node3D:
	var shell := _part(LEFT if side < 0 else RIGHT, self)
	_part(LEFT_BOLTS if side < 0 else RIGHT_BOLTS, shell)
	if foot:
		reshape(shell, _under_the_spire.bind(side))
	shell.scale = Vector3(0.5, 1.0, 0.5)
	shell.global_position = center + Vector3(side * 2.0, 19.0, 0.0)
	return shell


# A foot is as wide as its lane allows down where the ball rolls, and spreads upwards until it carries the whole half
# of the spire above it. The two feet meet over the lane.
static func _under_the_spire(at: Vector3, side: int) -> Vector3:
	var share := smoothstep(FLARE_FROM_Y, FLARE_TO_Y, at.y)
	var out := lerpf(at.x * side, remap(at.x * side, -4.0, 4.0, FLARE_IN_X, FLARE_OUT_X), share)
	return Vector3(out * side, at.y, at.z * lerpf(1.0, FLARE_Z, share))


# Move the points of a piece's meshes. Each piece gets meshes of its own.
static func reshape(piece: Node3D, moved: Callable) -> void:
	var parts := piece.find_children("*", "MeshInstance3D", true, false)
	if piece is MeshInstance3D:
		parts.append(piece)
	for part: MeshInstance3D in parts:
		var mesh := ArrayMesh.new()
		for i in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in points.size():
				points[k] = moved.call(points[k])
			arrays[Mesh.ARRAY_VERTEX] = points
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(i, part.mesh.surface_get_material(i))
		var paints := range(part.get_surface_override_material_count()).map(func(i): return part.get_surface_override_material(i))
		part.mesh = mesh
		for i in paints.size():
			part.set_surface_override_material(i, paints[i])


# Both halves sample the same cliff bands in world space.
static func _part(scene: PackedScene, parent: Node3D) -> Node3D:
	var piece := scene.instantiate() as Node3D
	parent.add_child(piece)
	for part: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i)
			if source.resource_name == "strike_glass":
				part.set_surface_override_material(i, VEIN)
				continue
			var mat := source.duplicate() as BaseMaterial3D
			if source.resource_name == "stone":
				var rock := ShaderMaterial.new()
				rock.shader = load("res://assets/park/highdraft_spire.gdshader")
				part.set_surface_override_material(i, rock)
				continue
			elif source.resource_name == "cast_bronze":
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = Color.WHITE
				mat.metallic = 0.24
				mat.roughness = 0.86
				mat.metallic_specular = 0.24
			_fade(mat)
			part.set_surface_override_material(i, mat)
	return piece


# Detach the lenses and their surface overrides before their RIDs retire.
static func strip(owner: Node3D) -> void:
	for mesh: MeshInstance3D in owner.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = null
		for i in mesh.get_surface_override_material_count():
			mesh.set_surface_override_material(i, null)


func _exit_tree() -> void:
	strip(self)


static func paint(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade(mat)
	return mat


# Discard pixels close to the chase camera without hiding distant markers.
static func _fade(mat: BaseMaterial3D) -> void:
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 10.0
