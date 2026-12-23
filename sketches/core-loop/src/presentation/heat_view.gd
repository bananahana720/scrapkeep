extends Node3D
# What heat looks like: the fires, water, wax and lamps of one HeatWorks, and the glow on the ball that has been in them.

const HeatWorks := preload("res://src/world/heat_works.gd")
const BallLamp := preload("res://src/presentation/ball_lamp.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FiredClay := preload("res://src/world/fired_clay.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

const GREY := Color(0.42, 0.42, 0.44)
const FIRE := Color(1.0, 0.52, 0.16)
const BLUE := Color(0.03, 0.14, 1.0)
const GLAZE := Color(0.45, 0.72, 0.62, 0.55)
const WATER := Color(0.35, 0.55, 0.8, 0.85)
const WAX := Color(0.78, 0.66, 0.40)
const CLAY := Color(0.95, 0.68, 0.52)
const SOOT := Color(0.03, 0.028, 0.03)
const TRAIL_S := 0.67
const STEAM_THIN_M := Vector2(6.0, 26.0)
const FLAME_MPS := 6.0
const EYE_REST := 0.12
const EYE_BARS := 7
const EYE_DEPTH := Color(0.10, 0.22, 0.20)
const BELTS := 7
# The ones below it would bar the door.
const FIRST_BELT := 2
# Lights outlive a stage, so there are always the same few, and they go to what burns nearest to the ball.
const LIGHTS := 6
const LIGHTS_EVERY_S := 0.2
const LIGHT_SEEN_M := 190.0

var works: HeatWorks
var ball
var _on: Node3D
# One for each row of the works, in its order. A row changes while the game runs, so it cannot be a key itself.
var _views: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _wait := 0.0
var _burnt := {}
var _brick: StandardMaterial3D
var _iron: StandardMaterial3D
var _hot_iron: StandardMaterial3D
var _brick_inside: StandardMaterial3D
var _lamp := BallLamp.new()
var _shell: MeshInstance3D
var _shell_look: ShaderMaterial
var _sparks: GPUParticles3D
var _trail: GPUParticles3D
var _trail_s := 0.0


func _ready() -> void:
	top_level = true
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.visible = false
		add_child(light)
		_lights.append(light)
	add_child(_lamp)
	_dress_ball()


# Everything that belongs to `from` hangs under it and goes when it goes.
func show_works(ball_ref, from: HeatWorks) -> void:
	ball = ball_ref
	works = from
	_wait = 0.0
	_views = []
	_burnt = {}
	_on = Node3D.new()
	works.add_child(_on)
	for r in works.rows:
		_views.append(_view(r))
	works.thrown.connect(func(at: Vector3, heat: float, _velocity: Vector3) -> void:
		_trail_s = TRAIL_S
		_puff(at, heat))
	works.popped.connect(_puff.bind(0.4))
	works.burst.connect(func(at: Vector3) -> void:
		for i in 5:
			_puff(at + Vector3(sin(i * TAU / 5.0) * 7.0, 0.0, cos(i * TAU / 5.0) * 7.0), 1.0))


func _view(r: Dictionary) -> Node3D:
	if r.kind == "fuse":
		return _fuse(r)
	if r.kind == "firing":
		return null
	if r.kind == "bottle":
		return _bottle(r)
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = r.size
	var color := GREY
	var glow := 0.0
	var up := 0.0
	match r.kind:
		"fire":
			mesh.size.y = 0.12
			up = HeatWorks.SUNK_M.fire - r.size.y * 0.5 + 0.05
			color = BLUE if r.row.has("top") else FIRE
			glow = 0.8 if r.row.has("top") else 1.6
			view.add_child(flames(r.size, r.row.has("top")))
		"pool":
			mesh.size.y = 0.1
			up = 0.08
			color = WATER
			glow = 0.25
		"melt":
			color = GLAZE if r.row.get("form", "") == "glass" else WAX
			glow = 0.12
			if r.row.has("loose"):
				_door_frame(r, view)
				var gap := flames(Vector3(r.size.x, 0.2, 3.0), false)
				gap.position.y = -r.size.y * 0.5
				gap.emitting = false
				view.add_child(gap)
		"draught":
			view.add_child(_embers(r.size))
		"gate":
			color = SOOT if r.row.get("form", "") == "post" else CLAY
		"lamp":
			mesh.size = Vector3(1.2, 3.5, 1.2)
			color = CLAY
		"bubble":
			var ball_of := SphereMesh.new()
			ball_of.radius = r.size.x * 0.5
			ball_of.height = r.size.x
			var stick := MeshInstance3D.new()
			var pipe := BoxMesh.new()
			pipe.size = Vector3(0.12, r.size.y - r.size.x, 0.12)
			stick.mesh = pipe
			stick.position.y = -r.size.y * 0.5
			stick.material_override = paint(SOOT, 0.0)
			view.add_child(stick)
			view.mesh = ball_of
			up = (r.size.y - r.size.x) * 0.5
			color = FIRE
			glow = 0.45
		"eye":
			var glass := CylinderMesh.new()
			glass.top_radius = r.size.x * 0.5
			glass.bottom_radius = glass.top_radius
			glass.height = 0.1
			var rim := MeshInstance3D.new()
			var iron := TorusMesh.new()
			iron.inner_radius = glass.top_radius - 0.2
			iron.outer_radius = glass.top_radius + 0.8
			rim.mesh = iron
			rim.scale.y = 0.2
			rim.material_override = paint(SOOT, 0.0)
			view.add_child(rim)
			# The bars of the grate below, as they show through the glass.
			for i in EYE_BARS:
				var off := (float(i + 1) / (EYE_BARS + 1) * 2.0 - 1.0) * glass.top_radius
				var bar := MeshInstance3D.new()
				var iron_bar := BoxMesh.new()
				iron_bar.size = Vector3(0.5, 0.02, 2.0 * sqrt(glass.top_radius * glass.top_radius - off * off))
				bar.mesh = iron_bar
				bar.position = Vector3(off, 0.05, 0.0)
				bar.material_override = rim.material_override
				view.add_child(bar)
			view.mesh = glass
			up = 0.04 - r.size.y * 0.5
			color = EYE_DEPTH
			glow = 2.0
	if r.row.has("sheet"):
		up = 0.0
		view.mesh = _sheet(r)
		_burn_on(view, r)
	elif r.kind != "draught" and view.mesh == null:
		view.mesh = mesh
	view.material_override = paint(color, glow)
	if r.kind == "gate":
		# A ball that hugs it has the lens behind it.
		view.material_override = ClearViewProps.material(view.material_override)
	view.top_level = true
	_on.add_child(view)
	view.global_transform = r.frame.translated_local(Vector3.UP * up)
	return view


# The top of a fire bed or of water, as the ground it lies on makes it.
static func _sheet(r: Dictionary) -> ArrayMesh:
	var bits: Vector2i = r.row.sheet.bits
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in r.row.sheet.points:
		skin.add_vertex(r.inverse * p)
	for j in bits.y:
		for i in bits.x:
			var at := j * (bits.x + 1) + i
			for k in [at, at + 1, at + bits.x + 1, at + 1, at + bits.x + 2, at + bits.x + 1]:
				skin.add_index(k)
	skin.generate_normals()
	return skin.commit()


# Flames stand on the bed wherever it goes.
static func _burn_on(view: Node3D, r: Dictionary) -> void:
	if r.kind != "fire":
		return
	var points: PackedVector3Array = r.row.sheet.points
	var places := Image.create(points.size(), 1, false, Image.FORMAT_RGBF)
	for i in points.size():
		var p: Vector3 = r.inverse * points[i]
		places.set_pixel(i, 0, Color(p.x, p.y, p.z))
	var way: ParticleProcessMaterial = view.get_child(0).process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	way.emission_point_texture = ImageTexture.create_from_image(places)
	way.emission_point_count = points.size()


# Somebody walled this up from outside: a brick arch, and the fire behind it shows in the cracks and the peep holes.
# The arch stays when the door is gone.
func _door_frame(r: Dictionary, view: Node3D) -> void:
	var size: Vector3 = r.size
	var half := size * 0.5
	var brick := ClearViewProps.material(FiredClay.surface(CLAY))
	var hot := paint(FIRE, 1.4)
	var face := -half.z - 0.03
	for part: Array in [
			[Vector3(-half.x - 0.7, 0.4, 0.0), Vector3(1.4, size.y + 0.8, 2.6), brick], [Vector3(half.x + 0.7, 0.4, 0.0), Vector3(1.4, size.y + 0.8, 2.6), brick],
			[Vector3(0.0, half.y + 0.7, 0.0), Vector3(size.x + 4.0, 1.4, 2.6), brick],
			[Vector3(0.0, -half.y + 0.15, face), Vector3(size.x, 0.3, 0.06), hot], [Vector3(0.0, half.y - 0.1, face), Vector3(size.x, 0.2, 0.06), hot],
			[Vector3(-half.x + 0.1, 0.0, face), Vector3(0.2, size.y, 0.06), hot], [Vector3(half.x - 0.1, 0.0, face), Vector3(0.2, size.y, 0.06), hot],
			[Vector3(-3.6, 0.6, face), Vector3(1.1, 0.7, 0.06), hot], [Vector3(0.0, 0.6, face), Vector3(1.1, 0.7, 0.06), hot], [Vector3(3.6, 0.6, face), Vector3(1.1, 0.7, 0.06), hot]]:
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		piece.mesh = box
		piece.position = part[0]
		piece.material_override = part[2]
		if part[2] == hot:
			view.add_child(piece)
		else:
			piece.top_level = true
			_on.add_child(piece)
			piece.global_transform = r.frame.translated_local(part[0])


# One bit of rope per piece of its line. What has burnt is black, and sparks fly where it burns.
func _fuse(r: Dictionary) -> Node3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = BoxMesh.new()
	many.instance_count = r.line.size() - 1
	for i in many.instance_count:
		var from: Vector3 = r.line[i]
		var way: Vector3 = r.line[i + 1] - from
		var side := way.cross(Vector3.UP).normalized() * 0.5
		many.set_instance_transform(i, Transform3D(Basis(side, way.cross(side).normalized() * -0.5, way * 1.02), from + way * 0.5))
		many.set_instance_color(i, WAX)
	var rope := MultiMeshInstance3D.new()
	rope.multimesh = many
	rope.top_level = true
	var look := paint(Color.WHITE, 0.0)
	look.vertex_color_use_as_albedo = true
	rope.material_override = look
	var spark := cloud(60, 0.5, Vector2(0.5, 0.5), Color(1.0, 0.85, 0.5, 1.0), Color(1.0, 0.3, 0.05, 0.0))
	var fly: ParticleProcessMaterial = spark.process_material
	fly.direction = Vector3.UP
	fly.spread = 70.0
	fly.initial_velocity_min = 4.0
	fly.initial_velocity_max = 10.0
	fly.gravity = Vector3(0, -14, 0)
	spark.local_coords = false
	spark.emitting = false
	spark.top_level = true
	rope.add_child(spark)
	_on.add_child(rope)
	return rope


# A kiln that is being fired: its hearths burn high one after another, a bottle's belts glow from the lowest up, and
# its draught carries twice the sparks. A door the beat shook loose has fire behind it.
func _show_share(r: Dictionary, view: Node3D) -> void:
	match r.kind:
		"fire":
			var way: ParticleProcessMaterial = view.get_child(0).process_material
			var high: float = FLAME_MPS * (1.0 + 2.0 * HeatWorks.height(r))
			if way.initial_velocity_max != high:
				way.initial_velocity_max = high
		"eye":
			FlashGuard.set_emission(view.material_override, EYE_REST, EYE_REST + 3.0 * r.share)
		"draught":
			view.get_child(0).speed_scale = HeatWorks.pull(r)
		"bottle":
			var belts := view.get_child(0).get_children()
			for i in belts.size():
				var iron := _hot_iron if r.share * belts.size() > i else _iron
				if belts[i].material_override != iron:
					belts[i].material_override = iron
		"melt":
			if view.get_child_count() > 0:
				view.get_child(-1).emitting = r.get("ajar", 0.0) > 0.0


func _burn(r: Dictionary, rope: MultiMeshInstance3D) -> void:
	var at := HeatWorks.spark(r)
	var spark: GPUParticles3D = rope.get_child(0)
	spark.emitting = at.is_finite()
	if spark.emitting:
		spark.global_position = at
	var many := rope.multimesh
	var black := burnt_bits(r)
	for i in many.instance_count:
		many.set_instance_color(i, SOOT if i < black else WAX)


static func burnt_bits(r: Dictionary) -> int:
	var gone := 0.0
	for i in r.line.size() - 1:
		if gone >= r.burnt:
			return i
		gone += r.line[i].distance_to(r.line[i + 1])
	return r.line.size() - 1


# Child 0 is the part that bursts, child 1 the stump that stays.
func _bottle(r: Dictionary) -> Node3D:
	if _brick == null:
		_brick = paint(CLAY, 0.0)
		_brick.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Drawn only from within: the wall between the camera and the ball is not there.
		_brick_inside = paint(CLAY, 0.0)
		_iron = paint(SOOT, 0.0)
		_hot_iron = paint(FIRE, 2.2)
	var holder := Node3D.new()
	holder.top_level = true
	_on.add_child(holder)
	holder.global_transform = r.frame
	for rings: Array in [[HeatWorks.STUMP_RINGS, HeatWorks.BOTTLE.size() - 1], [0, HeatWorks.STUMP_RINGS]]:
		var skin := SurfaceTool.new()
		skin.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in HeatWorks.bottle_faces(r.size, rings[0], rings[1]):
			skin.add_vertex(p)
		skin.generate_normals()
		var wall := MeshInstance3D.new()
		wall.mesh = skin.commit()
		wall.material_override = _brick
		holder.add_child(wall)
	for i in BELTS:
		var up := (i + 0.6) / BELTS
		var out_m := 0.0
		for k in range(1, HeatWorks.BOTTLE.size()):
			var low: Array = HeatWorks.BOTTLE[k - 1]
			var high: Array = HeatWorks.BOTTLE[k]
			if up >= low[1] and up <= high[1]:
				out_m = lerpf(low[0], high[0], (up - low[1]) / (high[1] - low[1])) * r.size.x * 0.5
		var ring := TorusMesh.new()
		ring.inner_radius = out_m - 0.1
		ring.outer_radius = out_m + 0.35
		var belt := MeshInstance3D.new()
		belt.mesh = ring
		belt.position.y = (up - 0.5) * r.size.y
		belt.material_override = _iron
		belt.visible = i >= FIRST_BELT
		holder.get_child(0).add_child(belt)
	return holder


# What gives light now: [place, colour, energy, range].
func _burning() -> Array:
	var out := []
	for r in works.rows:
		match r.kind:
			"fire":
				out.append([r.frame.origin + Vector3.UP * 4.0, BLUE if r.row.has("top") else FIRE, (1.6 if r.row.has("top") else 3.0) + 4.0 * HeatWorks.height(r), 34.0])
			"bottle":
				if r.share > 0.0:
					out.append([r.frame.origin + Vector3.UP * r.size.y * (r.share - 0.4), FIRE, 6.0 * r.share, 40.0])
			"melt":
				if r.row.has("loose") and not r.open:
					out.append([r.frame * Vector3(0.0, 0.0, -5.0), FIRE, 2.5, 22.0])
			"eye":
				if r.share > 0.0:
					out.append([r.frame.origin + Vector3.UP * 5.0, WAX, FlashGuard.spike(0.0, 8.0 * r.share), 50.0])
			"lamp":
				if r.open:
					out.append([r.frame.origin + Vector3.UP * 3.5, FIRE, 5.0, 26.0])
			"fuse":
				var spark := HeatWorks.spark(r)
				if spark.is_finite():
					out.append([spark, FIRE, 6.0, 18.0])
	return out


func _share_lights(at: Vector3) -> void:
	var near := _burning().filter(func(b: Array) -> bool: return at.distance_to(b[0]) < LIGHT_SEEN_M)
	near.sort_custom(func(a: Array, b: Array) -> bool: return at.distance_squared_to(a[0]) < at.distance_squared_to(b[0]))
	for i in LIGHTS:
		_lights[i].visible = i < near.size()
		if i < near.size():
			_lights[i].global_position = near[i][0]
			_lights[i].light_color = near[i][1]
			_lights[i].light_energy = near[i][2]
			_lights[i].omni_range = near[i][3]


static func paint(color: Color, glow: float) -> StandardMaterial3D:
	var look := FiredClay.surface(color)
	if color.a < 1.0:
		# Water and glass: smooth, with only a breath of the brick's unevenness.
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_texture = null
		look.roughness_texture = null
		look.roughness = 0.1
		look.normal_scale = 0.12
	if glow > 0.0:
		look.emission_enabled = true
		look.emission = Color(color, 1.0) * glow
	return look


static func cloud(count: int, life: float, size: Vector2, color: Color, fade: Color) -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.amount = count
	out.lifetime = life
	var quad := QuadMesh.new()
	quad.size = size
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	soft.gradient = ramp
	look.albedo_texture = soft
	quad.material = look
	out.draw_pass_1 = quad
	var way := ParticleProcessMaterial.new()
	var tint := Gradient.new()
	tint.colors = PackedColorArray([color, fade])
	var texture := GradientTexture1D.new()
	texture.gradient = tint
	way.color_ramp = texture
	out.process_material = way
	return out


static func flames(size: Vector3, blue: bool) -> GPUParticles3D:
	var out := cloud(int(size.x * size.z * 0.5), 0.7, Vector2(1.6, 2.4), Color(0.08, 0.28, 1.0, 0.6) if blue else Color(1.0, 0.72, 0.3, 0.55), Color(0.1, 0.02, 0.7, 0.0) if blue else Color(0.9, 0.2, 0.05, 0.0))
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(size.x * 0.5, 0.1, size.z * 0.5)
	way.direction = Vector3.UP
	way.spread = 12.0
	way.initial_velocity_min = 2.5
	way.initial_velocity_max = FLAME_MPS
	way.gravity = Vector3.ZERO
	return out


# Air is seen by what it carries: sparks along the whole draught, faster than a ball rolls.
static func _embers(size: Vector3) -> GPUParticles3D:
	var out := cloud(int(clampf(size.x * size.z * 0.06, 40.0, 320.0)), 1.5, Vector2(0.4, 0.4), Color(1.0, 0.7, 0.3, 0.9), Color(1.0, 0.25, 0.05, 0.0))
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(size.x * 0.5, minf(size.y, 16.0) * 0.5, size.z * 0.5)
	way.direction = Vector3.BACK
	way.spread = 4.0
	way.initial_velocity_min = 22.0
	way.initial_velocity_max = 38.0
	way.gravity = Vector3.ZERO
	out.visibility_aabb = AABB(size * -0.5, size).grow(40.0)
	return out


func _puff(at: Vector3, heat: float) -> void:
	var out := cloud(70, 1.6, Vector2(5, 5), Color(0.95, 0.97, 1.0, 0.3), Color(0.8, 0.86, 0.95, 0.0))
	out.one_shot = true
	out.explosiveness = 0.94
	# Steam between the camera and the ball is thin, so the flight it gives stays in sight.
	var look: StandardMaterial3D = (out.draw_pass_1 as QuadMesh).material
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = STEAM_THIN_M.x
	look.distance_fade_max_distance = STEAM_THIN_M.y
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 1.5
	way.direction = Vector3.UP
	way.spread = 62.0
	way.initial_velocity_min = 5.0 + 6.0 * heat
	way.initial_velocity_max = 10.0 + 18.0 * heat
	way.damping_min = 8.0
	way.damping_max = 14.0
	way.gravity = Vector3(0, 2, 0)
	add_child(out)
	out.top_level = true
	out.global_position = at
	out.emitting = true
	out.finished.connect(out.queue_free)


func _dress_ball() -> void:
	_shell = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.07
	ball.height = 2.14
	_shell.mesh = ball
	# Bright at the rim, clear in the middle: the pilot stays in sight.
	_shell_look = ShaderMaterial.new()
	_shell_look.shader = Shader.new()
	_shell_look.shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never;\nuniform vec4 hot : source_color;\nvoid fragment() {\n\tfloat rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);\n\tALBEDO = hot.rgb * hot.a * (0.10 + 0.90 * rim);\n}"
	_shell.material_override = _shell_look
	add_child(_shell)
	_shell.top_level = true
	_sparks = cloud(90, 0.8, Vector2(0.35, 0.35), Color(1.0, 0.8, 0.4, 1.0), Color(1.0, 0.25, 0.05, 0.0))
	var way: ParticleProcessMaterial = _sparks.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 0.9
	way.spread = 180.0
	way.initial_velocity_max = 3.0
	way.gravity = Vector3(0, -6, 0)
	_sparks.local_coords = false
	add_child(_sparks)
	_sparks.top_level = true
	_trail = cloud(80, 1.1, Vector2(2.6, 2.6), Color(0.95, 0.97, 1.0, 0.4), Color(0.8, 0.86, 0.95, 0.0))
	_trail.local_coords = false
	_trail.emitting = false
	add_child(_trail)
	_trail.top_level = true


# The colours a smith reads: dull red, orange, straw, white.
static func heat_colour(value: float) -> Color:
	var steps := [Color(0.35, 0.02, 0.0), Color(0.9, 0.18, 0.03), Color(1.0, 0.5, 0.12), Color(1.0, 0.86, 0.55)]
	var at := clampf(value, 0.0, 1.0) * (steps.size() - 1)
	var i := mini(int(at), steps.size() - 2)
	return steps[i].lerp(steps[i + 1], at - i).lerp(Color(0.55, 0.78, 1.0), clampf((value - 1.0) / 0.4, 0.0, 1.0))


func _process(delta: float) -> void:
	visible = is_instance_valid(works) and works.is_visible_in_tree()
	if not visible:
		return
	var at: Vector3 = ball.shown_position()
	var heat := works.glow.value
	var colour := heat_colour(heat)
	_lamp.show_at(at, heat, colour)
	_shell.global_position = at
	_shell_look.set_shader_parameter("hot", Color(colour, minf(1.0, heat)))
	_sparks.global_position = at
	_sparks.emitting = heat > HeatWorks.BallGlow.HOT
	_trail.global_position = at
	_trail_s -= delta
	_trail.emitting = _trail_s > 0.0
	_wait -= delta
	if _wait <= 0.0:
		_wait = LIGHTS_EVERY_S
		_share_lights(at)
	for i in _views.size():
		var r: Dictionary = works.rows[i]
		var view := _views[i]
		match r.kind:
			"firing":
				continue
			"fuse":
				if r.burnt != _burnt.get(r.id, -1.0):
					_burnt[r.id] = r.burnt
					_burn(r, view)
				continue
			"melt", "gate", "bubble":
				view.visible = not r.open
			"bottle":
				view.get_child(0).visible = not r.open
				# Whoever is inside sees out.
				var inside := HeatWorks.within(r, at)
				var brick := _brick_inside if inside else _brick
				if view.get_child(0).material_override != brick:
					for wall: MeshInstance3D in view.get_children():
						wall.material_override = brick
					for belt: MeshInstance3D in view.get_child(0).get_children():
						belt.visible = not inside and belt.get_index() >= FIRST_BELT
		_show_share(r, view)
