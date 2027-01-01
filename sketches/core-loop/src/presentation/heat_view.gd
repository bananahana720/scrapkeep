extends Node3D
# What heat looks like: the fires, water, wax and lamps of one HeatWorks, and the glow on the ball that has been in them.

const HeatWorks := preload("res://src/world/heat_works.gd")
const HeatBeds := preload("res://src/presentation/heat_beds.gd")
const GlassWorks := preload("res://src/presentation/glass_works.gd")
const BallLamp := preload("res://src/presentation/ball_lamp.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FiredClay := preload("res://src/world/fired_clay.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const KilnRoad := preload("res://src/presentation/kiln_road.gd")
const BlastDust := preload("res://src/world/blast_dust.gd")
const KilnBodies := preload("res://src/presentation/kiln_bodies.gd")
const KilnDoor := preload("res://src/presentation/kiln_door.gd")

const GREY := Color(0.42, 0.42, 0.44)
const FIRE := Color(1.0, 0.52, 0.16)
const BLUE := Color(0.03, 0.14, 1.0)
const WAX := Color(0.78, 0.66, 0.40)
const CLAY := Color(0.95, 0.68, 0.52)
# One brick of a wall, and the joint between two.
const BRICK := Vector2(2.2, 0.9)
const JOINT := 0.10
# Old brick in the shade, far from the red of a danger.
const WALLED := Color(0.40, 0.31, 0.25)
const SOOT := Color(0.03, 0.028, 0.03)
const TRAIL_S := 0.67
# How large the steam of a cold ball is and that of a white one, and how many clouds of it there can be at once.
const STEAM_SCALE := Vector2(0.45, 1.15)
const CLOUDS := 3
# It bursts where the ball is so long after, or its whole show would be behind the camera.
const STEAM_AHEAD_S := 0.4
const STEAM_AHEAD_M := 14.0
# How hot a ball steams as much as a bubble that bursts.
const POPS := 0.0
const FLAME_MPS := 6.0
# Lights outlive a stage, so there are always the same few, and they go to what burns nearest to the ball.
const LIGHTS := 6
const LIGHTS_EVERY_S := 0.2
const LIGHT_SEEN_M := 190.0

var works: HeatWorks
var ball
var _on: Node3D
var _glass: GlassWorks
# One for each row of the works, in its order. A row changes while the game runs, so it cannot be a key itself.
var _views: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _wait := 0.0
var _burnt := {}
var _lamp := BallLamp.new()
var _shell: MeshInstance3D
var _shell_look: ShaderMaterial
var _sparks: GPUParticles3D
var _trail: GPUParticles3D
var _trail_s := 0.0
var _clouds: Array[Dictionary] = []


func _ready() -> void:
	top_level = true
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.visible = false
		add_child(light)
		_lights.append(light)
	add_child(_lamp)
	_dress_ball()
	_dress_steam()


# Everything that belongs to `from` hangs under it and goes when it goes.
func show_works(ball_ref, from: HeatWorks, ground := Callable()) -> void:
	ball = ball_ref
	works = from
	_wait = 0.0
	_views = []
	_burnt = {}
	_glass = GlassWorks.new()
	works.add_child(_glass)
	_glass.dress(works, works.land if works.land.is_valid() else ground)
	_on = Node3D.new()
	works.add_child(_on)
	for r in works.rows:
		_views.append(_view(r))
		if r.kind == "draught" and works.land.is_valid():
			_on.add_child(KilnRoad.over(r, works.land))
	works.thrown.connect(func(at: Vector3, heat: float, velocity: Vector3) -> void:
		_trail_s = TRAIL_S
		_steam(at + (Vector3(velocity.x, 0.0, velocity.z) * STEAM_AHEAD_S).limit_length(STEAM_AHEAD_M), heat))
	# What was in the kiln goes up out of its stump.
	works.burst.connect(func(at: Vector3) -> void: _steam(at, 1.0))
	var _steams := works.popped.connect(_steam.bind(POPS))


func _view(r: Dictionary) -> Node3D:
	if r.kind == "fuse":
		return _fuse(r)
	if r.kind == "firing":
		return null
	if r.kind in ["fire", "pool"]:
		return _bed(r)
	if r.kind == "bottle":
		return _bottle(r)
	if r.kind == "gate" and works.rows.any(func(kiln: Dictionary) -> bool: return kiln.kind == "bottle" and HeatWorks.within(kiln, r.frame.origin)):
		return _wicket(r)
	var own := _glass.view(r)
	if own != null:
		return _lay(own, own.transform)
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = r.size
	var color := GREY
	var glow := 0.0
	match r.kind:
		"melt":
			color = WAX
			glow = 0.12
			if r.row.has("loose"):
				_door_frame(r, view)
				var gap := flames(Vector3(r.size.x, 0.2, 3.0), false)
				gap.position.y = -r.size.y * 0.5
				gap.emitting = false
				view.add_child(gap)
		"draught":
			view.add_child(embers(r.size))
		"gate":
			color = SOOT
			if r.row.get("form", "") != "post":
				color = WALLED
				view.mesh = _courses(r.size)
		"lamp":
			mesh.size = Vector3(1.2, 3.5, 1.2)
			color = CLAY
	if r.kind != "draught" and view.mesh == null:
		view.mesh = mesh
	view.material_override = paint(color, glow)
	if r.kind == "gate":
		if color == WALLED:
			view.material_override = FiredClay.surface(color)
		# A ball that hugs it has the lens behind it.
		view.material_override = ClearViewProps.material(view.material_override)
	view.top_level = true
	_on.add_child(view)
	view.global_transform = r.frame
	return view


func _bed(r: Dictionary) -> Node3D:
	return _lay(HeatBeds.pool(r, GlassWorks.SaltPans.is_pan(r), GlassWorks.SaltPans.is_deep(r)) if r.kind == "pool" else HeatBeds.fire(r, works.land), r.frame)


func _lay(view: Node3D, at: Transform3D) -> Node3D:
	view.top_level = true
	_on.add_child(view)
	view.global_transform = at
	return view


# A wall of big bricks, course on course, each course half a brick further. It fills the box.
static func _courses(size: Vector3) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := maxi(1, roundi(size.y / BRICK.y))
	var tall := size.y / rows
	for row in rows:
		var from := -size.x * 0.5 - (BRICK.x * 0.5 if row % 2 == 1 else 0.0)
		while from < size.x * 0.5 - 0.05:
			var left := maxf(from, -size.x * 0.5)
			var right := minf(from + BRICK.x, size.x * 0.5)
			from += BRICK.x
			if right - left < JOINT * 2.0:
				continue
			var brick := BoxMesh.new()
			# Some stand a little proud of the others.
			brick.size = Vector3(right - left - JOINT, tall - JOINT, size.z - 0.12 * float((row * 7 + roundi(from)) % 3))
			tool.append_from(brick, 0, Transform3D(Basis.IDENTITY, Vector3((left + right) * 0.5, (row + 0.5) * tall - size.y * 0.5, 0.0)))
	# What shows in the joints.
	var mortar := BoxMesh.new()
	mortar.size = Vector3(size.x, size.y, size.z * 0.7)
	tool.append_from(mortar, 0, Transform3D.IDENTITY)
	return tool.commit()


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


# A kiln that is being fired: its hearths burn high one after another, and
# its draught carries twice the sparks. A door the beat shook loose has fire behind it.
func _show_share(r: Dictionary, view: Node3D) -> void:
	match r.kind:
		"fire":
			HeatBeds.burn_high(view, r, HeatWorks.height(r))
		"eye":
			GlassWorks.GlassEye.burn(view, r.share)
		"draught":
			view.get_child(0).speed_scale = HeatWorks.pull(r)
		"melt":
			if r.row.has("loose"):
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


func _bottle(r: Dictionary) -> Node3D:
	var kiln := KilnBodies.new()
	_on.add_child(kiln)
	kiln.top_level = true
	kiln.global_transform = r.frame
	kiln.build(r)
	return kiln


# A gate in the door of a kiln is that door, bricked up.
func _wicket(r: Dictionary) -> Node3D:
	var door := KilnDoor.new()
	door.build(r)
	return _lay(door, r.frame)


# What gives light now: [place, colour, energy, range].
func _burning() -> Array:
	var out := []
	for r in works.rows:
		match r.kind:
			"fire":
				var row: Dictionary = r.row
				var high := row.has("top")
				out.append([r.frame.origin + Vector3.UP * 4.0, BLUE if high else FIRE, (1.6 if high else 3.0) + 4.0 * HeatWorks.height(r), 34.0])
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
	out.append_array(_glass.lights())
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
		# Glass: smooth, with only a breath of the brick's unevenness.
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
static func embers(size: Vector3) -> GPUParticles3D:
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


# The steam of a ball that is quenched, the oldest cloud used again.
func _steam(at: Vector3, heat: float) -> void:
	var one: Dictionary = _clouds.pop_front()
	_clouds.append(one)
	one.on.global_position = at + Vector3.DOWN * 0.7
	one.on.scale = Vector3.ONE * lerpf(STEAM_SCALE.x, STEAM_SCALE.y, minf(1.0, heat))
	var steam: BlastDust = one.steam
	steam.stand_on(at.y - 1.0)
	one.t = 0.0


func _dress_steam() -> void:
	for i in CLOUDS:
		var on := Node3D.new()
		on.name = "Steam%d" % i
		add_child(on)
		on.top_level = true
		var steam := BlastDust.new()
		steam.build_steam(on, i + 1)
		_clouds.append({"on": on, "steam": steam, "t": BlastDust.GONE_S})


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
	_glass.show_now(delta, at)
	for one in _clouds:
		if one.t < BlastDust.GONE_S:
			one.t += delta
			var steam: BlastDust = one.steam
			steam.pose(one.t)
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
				if view is KilnDoor:
					(view as KilnDoor).show_now(delta)
				else:
					view.visible = not r.open
			"bottle":
				(view as KilnBodies).show_now(at, delta)
		_show_share(r, view)
