extends Node
# The photo studio of asset_capture.gd: one lens, one set of lights and one ground for every subject of the player's
# guide. Everything on the table is built by the game's own code and wears the game's own materials.
#
# A shot: {"id", "subject", "yaw", "pitch", "fill", "clip", "time", "pose", "look", "explode", "spread", "dist", "leave_below", "bar", "beside"}.
# "subject" is kind:name. pilot, ball and part (as it sits on the ball) need no running game. hung (as it hangs on a
# road rack), warden, work and an enemy without a body of its own take the thing from the running game of the host.
# "yaw" turns the subject on the table, 0 is its front. "fill" is the share of the picture it takes.
# "dist" fixes the camera's distance instead, so that several subjects keep their true size to each other.
# "beside" puts the ball of this pilot next to the subject, for its size.
# "explode" moves every separate part away from the middle, by this share of its own distance from it, weighted by "spread".

const Accretion := preload("res://src/build/accretion.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const Preview := preload("res://src/ui/class_preview.gd")
const WorldGrade := preload("res://src/presentation/world_grade.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")

const SIZE := Vector2i(1920, 1200)
const FOV := 22.0
const DRAW_FRAMES := 24
const EXPOSURE := 1.0
const FILL := 0.22
const GROUND := Color("aaa093")
const PAPER_LAYER := 2
const BAR_LIGHT := Color("d8cfc0")
const BAR_DARK := Color("37332f")
# Lengths of the scale mark, in metres. The one nearest to this share of the picture's width is laid out.
const BARS := [0.05, 0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0]
const BAR_SHARE := 0.16
# Lamps by place, size and strength, all in units of the subject's radius, so a part and a crane get the same light.
const LAMPS := {
	"Key": {"at": Vector3(-2.8, 3.6, 1.8), "size": Vector2(1.6, 1.6), "energy": 6.5, "colour": Color(1.0, 0.95, 0.88), "shadow": true},
	"Rim": {"at": Vector3(2.9, 2.3, -3.0), "size": Vector2(0.9, 4.0), "energy": 14.0, "colour": Color(0.86, 0.93, 1.0), "shadow": false},
}
const SKY := """shader_type sky;
uniform vec3 key_way;
uniform vec3 rim_way;
void sky() {
	float up = EYEDIR.y * 0.5 + 0.5;
	vec3 room = mix(vec3(0.10, 0.088, 0.076), vec3(0.30, 0.29, 0.28), smoothstep(0.25, 1.0, up));
	float key = smoothstep(0.80, 0.90, dot(EYEDIR, key_way));
	float rim = smoothstep(0.93, 0.97, dot(EYEDIR, rim_way));
	COLOR = room + vec3(1.0, 0.95, 0.88) * key * 2.6 + vec3(0.86, 0.93, 1.0) * rim * 3.0;
}
"""
const SAMPLES := 6000

var _view: SubViewport
var _camera: Camera3D
var _table: Node3D
var _set: Node3D
var _env: Environment
var _lamps: Dictionary[String, AreaLight3D] = {}


func open() -> void:
	name = "Studio"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.size = SIZE
	_view.msaa_3d = Viewport.MSAA_8X
	_view.use_taa = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.positional_shadow_atlas_size = 8192
	add_child(_view)
	_env = _room()
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.environment = _env
	_view.add_child(_camera)
	_camera.make_current()
	# The lamps outlive every shot: one freed between two pictures crashes the renderer.
	for id: String in LAMPS:
		var lamp := AreaLight3D.new()
		lamp.name = id
		lamp.area_normalize_energy = true
		lamp.light_color = LAMPS[id]["colour"]
		lamp.shadow_enabled = LAMPS[id]["shadow"]
		# The back lamp would draw a hard band on the paper behind the subject.
		lamp.light_cull_mask = 1 | (PAPER_LAYER if id == "Key" else 0)
		_view.add_child(lamp)
		_lamps[id] = lamp


# Draws one shot and returns what was drawn: the picture, and the facts its label needs.
func shoot(shot: Dictionary, host: Object, tweak := {}) -> Dictionary:
	if _table != null:
		_table.free()
		_set.free()
	_table = Node3D.new()
	_table.name = "Table"
	_view.add_child(_table)
	var subject: Node3D = await _subject(shot, host)
	if subject == null:
		return {"error": "no such subject: %s" % shot["subject"]}
	for i in 3:
		await RenderingServer.frame_post_draw
	_pose(subject, shot)
	_table.rotation.y = PI + deg_to_rad(float(shot.get("yaw", 0.0)))
	for i in 2:
		await RenderingServer.frame_post_draw
	_leave_out(subject, float(shot.get("leave_below", 0.0)))
	var parts := _spread(subject, shot)
	for view: GeometryInstance3D in _seen(_table):
		if view.transparency == 0.0 and not bool(view.get_meta("no_shadow", false)):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var points := _points(_table)
	if points.is_empty():
		return {"error": "nothing to see: %s" % shot["subject"]}
	var box := _box(points)
	_table.position -= Vector3(box.get_center().x, box.position.y - float(shot.get("lift", 0.0)) * box.size.y, box.get_center().z)
	if shot.has("beside"):
		_put_ball(String(shot["beside"]), box)
	points = _points(_table)
	box = _box(points)
	var radius := maxf(box.size.length() * 0.5, 0.01)
	_frame(points, box, shot)
	_build_set(box, radius, tweak)
	var bar := _lay_bar(box, shot)
	WornPaint.material().set_shader_parameter("lens_fade", Vector2(0.0, 0.01))
	WornPaint.glass().set_shader_parameter("lens_fade", Vector2(0.0, 0.01))
	for i in DRAW_FRAMES:
		await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	WornPaint.material().set_shader_parameter("lens_fade", WornPaint.LENS_FADE)
	WornPaint.glass().set_shader_parameter("lens_fade", WornPaint.LENS_FADE)
	return {"image": image, "size_m": [box.size.x, box.size.y, box.size.z], "distance_m": _camera.position.distance_to(box.get_center()),
		"bar": bar, "parts": parts, "triangles": _triangles(_table)}


func _subject(shot: Dictionary, host: Object) -> Node3D:
	var kind := String(shot["subject"]).get_slice(":", 0)
	var id := String(shot["subject"]).get_slice(":", 1)
	var made: Node3D = null
	match kind:
		"pilot", "ball":
			made = _rider(id, String(shot.get("look", "")), kind == "pilot")
		"part":
			made = Accretion.piece(id)
		"hung":
			var racks: Node = await host.studio_racks()
			if racks != null:
				made = racks.hung_piece(id)
		"enemy":
			if float(shot.get("explode", 0.0)) > 0.0 and MachineBody.parts_scene(id) != null:
				made = MachineBody.dressed_parts(id)
			elif MachineBody.built(id):
				made = Node3D.new()
				_table.add_child(made)
				MachineBody.stand(id, made, 0.0)
				return made
			else:
				made = still_of(await host.studio_enemy(id))
		"warden":
			made = still_of(await host.studio_warden())
		"work":
			made = still_of(await host.studio_work(id))
	if made != null and made.get_parent() == null:
		_table.add_child(made)
	return made


# The pilot seated in the ball as the pilot card builds both, taken off the card's own set.
func _rider(id: String, look: String, alone: bool) -> Node3D:
	var card := Preview.new(null, Vector2(64.0, 64.0))
	card.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(card)
	var sitter: Dictionary = card.build_sitter(ClassDef.by_id(id), look)
	var taken: Node3D = sitter["pilot" if alone else "ball"]
	taken.reparent(_table, false)
	taken.set_meta("animator", sitter["animator"])
	if alone:
		taken.transform = Transform3D.IDENTITY
	card.hide()
	_table.tree_exiting.connect(card.queue_free)
	return taken


# On the right of the picture and a little nearer to the lens, whichever way the subject is turned.
func _put_ball(pilot: String, box: AABB) -> void:
	var ball := _rider(pilot, "", false)
	var room := _box(_points(ball))
	var wide := room.size.x
	var spot := Vector3(box.size.x * 0.5 + wide * 0.75, 0.0, box.size.z * 0.5 - wide * 0.5)
	ball.global_position += spot - Vector3(room.get_center().x, room.position.y, room.get_center().z)


func _pose(subject: Node3D, shot: Dictionary) -> void:
	var animator = subject.get_meta("animator") if subject.has_meta("animator") else null
	var clip := String(shot.get("clip", "idle_loop"))
	if animator != null and animator.has_animation(clip):
		animator.process_mode = Node.PROCESS_MODE_ALWAYS
		animator.play(clip)
		animator.seek(float(shot.get("time", 0.4)), true)
		animator.pause()
	var machine := subject.get_node_or_null("Machine")
	if machine != null and shot.has("pose") and not machine.strike_pose(shot["pose"]):
		printerr("no pose ", shot["pose"], " for ", shot["subject"])
	for bones: Skeleton3D in subject.find_children("*", "Skeleton3D", true, false):
		bones.force_update_all_bone_transforms()


# A copy that stands still: every mesh the player sees of a thing, where it is now, in the material it wears now.
static func still_of(source: Node3D) -> Node3D:
	if source == null:
		return null
	var still := Node3D.new()
	var home := Transform3D(Basis(Vector3.UP, source.global_rotation.y), source.global_position).affine_inverse()
	for view in _seen(source):
		if not (view is MeshInstance3D or view is MultiMeshInstance3D):
			continue
		var copy: GeometryInstance3D
		if view is MultiMeshInstance3D:
			copy = MultiMeshInstance3D.new()
			copy.multimesh = view.multimesh
		else:
			copy = MeshInstance3D.new()
			var skinned: bool = view.skin != null and view.get_node_or_null(view.skeleton) is Skeleton3D
			copy.mesh = view.bake_mesh_from_current_skeleton_pose() if skinned else view.mesh
			for i in view.get_surface_override_material_count():
				copy.set_surface_override_material(i, view.get_active_material(i))
		copy.name = view.name
		copy.material_override = view.material_override
		copy.material_overlay = view.material_overlay
		copy.transform = home * view.global_transform
		for property in view.get_property_list():
			if String(property["name"]).begins_with("instance_shader_parameters/"):
				copy.set(property["name"], view.get(property["name"]))
		still.add_child(copy)
	return still


static func _seen(root: Node) -> Array:
	return (root.find_children("*", "GeometryInstance3D", true, false) + ([root] if root is GeometryInstance3D else [])).filter(
		func(view: GeometryInstance3D) -> bool: return view.is_visible_in_tree() and view.layers != 0 and not (view is Label3D or view is SpriteBase3D or view is GPUParticles3D or view is CPUParticles3D))


# Leaves out what lies loose below this share of the subject's height, such as a barrel it has thrown.
func _leave_out(subject: Node3D, share: float) -> void:
	if share <= 0.0:
		return
	var box := _box(_points(subject))
	for view: GeometryInstance3D in _seen(subject):
		if (view.global_transform * view.get_aabb().get_center()).y < box.position.y + box.size.y * share:
			view.hide()


# Moves the separate parts apart and says their names.
func _spread(subject: Node3D, shot: Dictionary) -> Array:
	var views := _seen(subject).filter(func(view) -> bool: return view is MeshInstance3D and view.mesh != null)
	var by := float(shot.get("explode", 0.0))
	if by > 0.0:
		var middle := _box(_points(subject)).get_center()
		var ways: Array = shot.get("spread", [1.0, 1.0, 1.0])
		var moves := {}
		for view: MeshInstance3D in views:
			var way: Vector3 = view.global_transform * view.get_aabb().get_center() - middle
			moves[view] = _table.global_basis.inverse() * way * Vector3(ways[0], ways[1], ways[2]) * by
		for view: MeshInstance3D in moves:
			view.global_position += _table.global_basis * moves[view]
	return views.map(func(view) -> String: return String(view.name))


static func _points(root: Node) -> PackedVector3Array:
	var out := PackedVector3Array()
	for view in _seen(root):
		if view is MultiMeshInstance3D:
			for i in 8:
				out.append(view.global_transform * view.get_aabb().get_endpoint(i))
			continue
		if not view is MeshInstance3D or view.mesh == null:
			continue
		var mesh: Mesh = view.mesh
		if view.skin != null and view.get_node_or_null(view.skeleton) is Skeleton3D:
			mesh = view.bake_mesh_from_current_skeleton_pose()
		for i in mesh.get_surface_count():
			var spots: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for at in range(0, spots.size(), maxi(1, spots.size() / SAMPLES)):
				out.append(view.global_transform * spots[at])
	return out


static func _box(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


static func _triangles(root: Node) -> int:
	var count := 0
	for view in _seen(root):
		if view is MeshInstance3D and view.mesh != null:
			count += view.mesh.get_faces().size() / 3
	return count


# Steps back until the subject fills its share of the picture, and centres what is seen of it.
func _frame(points: PackedVector3Array, box: AABB, shot: Dictionary) -> void:
	var pitch := deg_to_rad(float(shot.get("pitch", 8.0)))
	var back := Vector3(0.0, sin(pitch), cos(pitch))
	var fill := float(shot.get("fill", 0.70))
	var target := box.get_center()
	var distance := float(shot.get("dist", box.size.length() * 3.0))
	var half := tan(deg_to_rad(FOV) * 0.5)
	var wide := float(SIZE.x) / float(SIZE.y)
	for step in 12:
		_camera.position = target + back * distance
		_camera.look_at(target)
		var to_lens := _camera.global_transform.affine_inverse()
		var low := Vector2.INF
		var high := -Vector2.INF
		for point in points:
			var seen := to_lens * point
			var on_film := Vector2(seen.x, seen.y) / (-seen.z * half)
			low = low.min(on_film)
			high = high.max(on_film)
		var off := (low + high) * 0.5
		target += (_camera.global_basis.x * off.x + _camera.global_basis.y * off.y) * half * distance
		if not shot.has("dist"):
			distance *= maxf((high.x - low.x) * 0.5 / wide / minf(fill * 1.12, 0.92), (high.y - low.y) * 0.5 / fill)
	target -= _camera.global_basis.y * half * distance * float(shot.get("drop", 0.04))
	_camera.position = target + back * distance
	_camera.look_at(target)
	_camera.near = distance * 0.02
	_camera.far = distance * 40.0


func _room() -> Environment:
	var env := Environment.new()
	var shader := Shader.new()
	shader.code = SKY
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("key_way", (LAMPS["Key"]["at"] as Vector3).normalized())
	look.set_shader_parameter("rim_way", (LAMPS["Rim"]["at"] as Vector3).normalized())
	env.sky = Sky.new()
	env.sky.sky_material = look
	env.sky.radiance_size = Sky.RADIANCE_SIZE_512
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = FILL
	WorldGrade.menu(env, EXPOSURE)
	env.ssao_enabled = true
	env.ssao_intensity = 2.2
	return env


func _build_set(box: AABB, radius: float, tweak: Dictionary) -> void:
	_set = Node3D.new()
	_set.name = "Set"
	_view.add_child(_set)
	_env.ssao_radius = radius * 0.35
	var floor_view := MeshInstance3D.new()
	floor_view.mesh = _sweep(radius)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(String(tweak.get("ground", GROUND.to_html())))
	paper.roughness = 0.95
	paper.metallic_specular = 0.15
	floor_view.material_override = paper
	floor_view.layers = PAPER_LAYER
	_set.add_child(floor_view)
	var middle := box.get_center()
	_env.ambient_light_energy = float(tweak.get("fill", FILL))
	var changes: Dictionary = tweak.get("lamps", {})
	for id: String in LAMPS:
		var row: Dictionary = (LAMPS[id] as Dictionary).duplicate()
		for key: String in changes.get(id, {}):
			var value = changes[id][key]
			row[key] = value if not value is Array else Vector3(value[0], value[1], value[2]) if value.size() == 3 else Vector2(value[0], value[1])
		var lamp := _lamps[id]
		lamp.area_size = (row["size"] as Vector2) * radius
		lamp.area_range = radius * 24.0
		# Measured on a part, a pilot and a machine: this keeps the paper equally bright under all sizes.
		lamp.light_energy = float(row["energy"]) * radius
		lamp.light_size = radius * 0.5
		lamp.position = middle + (row["at"] as Vector3) * radius
		lamp.look_at(middle)


# The paper: flat under the subject, then up in one wide bend, so there is no horizon.
static func _sweep(radius: float) -> ArrayMesh:
	var line := PackedVector2Array([Vector2(14.0, 0.0), Vector2(-5.0, 0.0)])
	for i in range(1, 25):
		var turn := PI * 0.5 * i / 24.0
		line.append(Vector2(-5.0 - 6.0 * sin(turn), 6.0 * (1.0 - cos(turn))))
	line.append(Vector2(-11.0, 30.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a := line[i] * radius
		var b := line[i + 1] * radius
		var wide := 40.0 * radius
		for corner: Vector3 in [Vector3(-wide, a.y, a.x), Vector3(-wide, b.y, b.x), Vector3(wide, b.y, b.x), Vector3(-wide, a.y, a.x), Vector3(wide, b.y, b.x), Vector3(wide, a.y, a.x)]:
			st.set_smooth_group(0)
			st.add_vertex(corner)
	st.index()
	st.generate_normals()
	return st.commit()


# A museum's scale mark on the ground before the subject. Returns its length and its two ends in the picture.
func _lay_bar(box: AABB, shot: Dictionary) -> Dictionary:
	if not bool(shot.get("bar", true)):
		return {}
	var distance := _camera.position.distance_to(box.get_center())
	var wide := 2.0 * tan(deg_to_rad(FOV) * 0.5) * distance * SIZE.x / SIZE.y
	var length: float = BARS[0]
	for one: float in BARS:
		if absf(log(one / (wide * BAR_SHARE))) < absf(log(length / (wide * BAR_SHARE))):
			length = one
	# On the ground below the lens axis, in the lower right of the picture.
	var foot := _way(Vector2(0.94, 0.93))
	var corner := _camera.position + foot * (_camera.position.y / maxf(-foot.y, 0.02))
	if foot.y >= -0.02:
		corner = Vector3(wide * 0.42, 0.0, box.end.z)
	var thick := wide * 0.0045
	for i in 4:
		var piece := MeshInstance3D.new()
		var block := BoxMesh.new()
		block.size = Vector3(length / 4.0, thick, thick * 2.4)
		piece.mesh = block
		var paint := StandardMaterial3D.new()
		paint.albedo_color = BAR_DARK if i % 2 == 0 else BAR_LIGHT
		paint.roughness = 0.9
		piece.material_override = paint
		_set.add_child(piece)
		piece.position = Vector3(corner.x - length + length * (i + 0.5) / 4.0, thick * 0.5, corner.z)
	var from := _on_film(Vector3(corner.x - length, thick, corner.z))
	var to := _on_film(Vector3(corner.x, thick, corner.z))
	return {"metres": length, "from": [from.x, from.y], "to": [to.x, to.y]}


# From a place in the picture, as shares of its width and height, to the direction of the ray through it, and back in pixels.
# The camera's own functions answer with the place it had one frame ago.
func _way(share: Vector2) -> Vector3:
	var half := tan(deg_to_rad(FOV) * 0.5)
	return (_camera.global_basis * Vector3((share.x * 2.0 - 1.0) * half * SIZE.x / SIZE.y, (1.0 - share.y * 2.0) * half, -1.0)).normalized()


func _on_film(point: Vector3) -> Vector2:
	var seen := _camera.global_transform.affine_inverse() * point
	var half := tan(deg_to_rad(FOV) * 0.5) * -seen.z
	return Vector2(seen.x / half * SIZE.y / SIZE.x + 1.0, 1.0 - seen.y / half) * 0.5 * Vector2(SIZE)
