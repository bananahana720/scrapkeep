extends RefCounted
## The far wall of a cavern: a banked curve that turns a fast ball along itself. It runs at `radius`
## round `centre`, over the headings `arc` (a heading of h points along (sin h, cos h)), off the floor
## on a quarter curve of `curl` metres up to `height`.

const STEP_DEG := 3.0
const CURL_STEPS := 7
## The lip leans back over the room, so a ball that runs up the face comes down inside.
const LIP_IN_M := 2.4
const LIP_UP_M := 1.6
const BACK_M := 4.0
## Each end rises out of the floor over this arc, so no end is a blunt edge.
const TAPER_DEG := 14.0
# Warm dark rock: cold blue in this cave means water.
const ROCK := Color("2e2824")
const ROCK_LIGHT := Color("41372f")


static func place(parent: Node3D, label: String, centre_xz: Vector2, ground: Callable, radius: float, arc: Vector2,
		curl: float, height: float) -> Node3D:
	var centre := Vector3(centre_xz.x, 0.0, centre_xz.y)
	var holder := Node3D.new()
	holder.name = label + "_wall"
	parent.add_child(holder, true)
	holder.position = centre - parent.position
	var rings := _rings(centre, ground, radius, arc, curl, height)
	var faces := PackedVector3Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for k in a.size() - 1:
			# Wound to face the room.
			var quad := [a[k], a[k + 1], b[k + 1], a[k], b[k + 1], b[k]]
			var shade := ROCK.lerp(ROCK_LIGHT, fposmod(float(i) * 0.37 + float(k) * 0.23, 1.0))
			for v: Vector3 in quad:
				faces.append(v)
				st.set_color(shade)
				st.add_vertex(v)
	st.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "Face"
	view.mesh = st.commit()
	view.material_override = _material()
	view.visibility_range_end = 320.0
	holder.add_child(view)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	holder.add_child(body)
	return holder


# One profile per step round the arc, from the floor in front out to the back of the rock.
static func _rings(centre: Vector3, ground: Callable, radius: float, arc: Vector2, curl: float, height: float) -> Array:
	var from := arc.x
	var to := arc.y
	var steps := maxi(2, ceili((to - from) / STEP_DEG))
	var rings: Array = []
	for i in steps + 1:
		var deg := lerpf(from, to, float(i) / steps)
		var rise := smoothstep(0.0, TAPER_DEG, minf(deg - from, to - deg))
		var out := Vector3(sin(deg_to_rad(deg)), 0.0, cos(deg_to_rad(deg)))
		var profile: Array = []
		for k in CURL_STEPS + 1:
			var a := PI * 0.5 * float(k) / CURL_STEPS
			profile.append(Vector2(radius - curl + curl * sin(a), curl * (1.0 - cos(a))))
		profile.append(Vector2(radius, height))
		profile.append(Vector2(radius - LIP_IN_M, height + LIP_UP_M))
		profile.append(Vector2(radius + BACK_M, height + LIP_UP_M + 1.0))
		profile.append(Vector2(radius + BACK_M + 2.0, -1.0))
		var ring := PackedVector3Array()
		for k in profile.size():
			var p: Vector2 = profile[k]
			var flat := out * p.x
			var floor_y := 0.0
			if ground.is_valid():
				floor_y = float(ground.call(centre.x + flat.x, centre.z + flat.z))
			# The foot sits just under the floor so a rolling ball meets no edge.
			var y := floor_y + p.y * rise - (0.06 if k == 0 else 0.0)
			ring.append(Vector3(flat.x, y, flat.z))
		rings.append(ring)
	return rings


static func _material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.metallic = 0.02
	# The chase camera backs through anything thinner than its framing distance: the rock is drawn
	# from the room's side only, and dissolves where the lens is against it.
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 9.0
	return mat
