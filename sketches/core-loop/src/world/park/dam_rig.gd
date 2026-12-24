extends Node3D


const LEAVES := ["gate_l", "gate_r"]
const OPEN_RAD := 0.62
const OPEN_CHANNEL_RAD := 1.35
const OPEN_SECONDS := 0.45
const CLOSE_SECONDS := 1.2
const MOUNTING := "dam_face"
const SEEK_EVERY := 0.5

const Augments := preload("res://src/movement/augments.gd")

const REACTOR := "res://src/combat/warden_reactor.gd"
const FlashGuard := preload("res://src/core/flash_guard.gd")
const DamWater := preload("res://src/world/park/dam_water.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const RIVER := preload("res://src/world/park/river.gdshader")
const POUR := preload("res://src/world/trough_fall.gdshader")
# How deep the race up the dam runs, where no ground lies under it, and how many metres of bank a metre of depth takes.
const RACE_DEEP_M := 1.4
const BANK_M_PER_M := 2.5
# The housing over the gates lets the water of a channel down behind the leaves, this far past their hinges. From there it
# spreads to the banks, this much wider on each side for every metre it runs.
const POUR_PAST_M := 1.6
const SPREADS := 0.7
# Its foam boils this far round the place where it lands.
const BOILS_M := 9.0
const QUIET := 0.8
# The leaves swing open behind the falling Warden. The water waits until the ride does.
const BREAKTHROUGH := preload("res://src/world/park/dam_ride.gd").STILL
const CLIMB := 1.27
const STAGGER := 0.32

const SPAN := "res://assets/models/park/flume_span.glb"

var props

var _elapsed := 0.0
var _water: MeshInstance3D
var _pour: MeshInstance3D
var _reflection: Decal
var _edge: ShaderMaterial
var _surface: ShaderMaterial
var _lake: MeshInstance3D
var _spans: Node3D
var _swell: AudioEffectAmplify
var _start := 0.0
var _races: Array[Node3D] = []
var landmark: Node3D
var leaves: Array[MeshInstance3D] = []
var rests: Array[Transform3D] = []
var warden: Node3D = null
var openness := 0.0
var _seek_left := 0.0
var _released := false
var _jam := 0.0
var _curtain: Node3D
var _channel_mode := false


static func attach(node: Node3D, recipe_props) -> Node:
	var found: Array[MeshInstance3D] = []
	for leaf: String in LEAVES:
		var view := node.get_node_or_null(leaf)
		if not view is MeshInstance3D:
			return null
		found.append(view)
	var rig = load("res://src/world/park/dam_rig.gd").new()
	rig.name = "DamRig"
	rig.landmark = node
	rig.props = recipe_props
	rig.leaves = found
	for view in found:
		rig.rests.append(view.transform)
	node.add_child(rig)
	return rig


# Build the materials, spray emitters and distant spans under the park cover.
func _ready() -> void:
	if AppShell.headless():
		return
	_surface = _water_material()
	_edge = load(REACTOR).sheet_material()
	_reservoir()
	for i in 3:
		var falls: Node3D = props.Anchor.make("spill_falls")
		falls.visible = false
		add_child(falls)
		_races.append(falls)


func release_gates(ride, heading: Vector3) -> void:
	if _released:
		return
	_released = true
	_channel_mode = ride.profile == "channel"
	_elapsed = 0.0
	_start = smoothstep(0.0, 1.0, openness)
	if AppShell.headless():
		return
	if not _channel_mode:
		_drop_reactor()
	var music := AudioServer.get_bus_index("Music")
	if music >= 0:
		_swell = AudioEffectAmplify.new()
		_swell.volume_db = -55.0
		AudioServer.add_bus_effect(music, _swell)
	if not _channel_mode:
		_surface = DamWater.river_material()
		_surface.set_shader_parameter("breadth", ride.width)
	_surface.set_shader_parameter("roll_over", ride.run + 40.0 if _channel_mode else ride.bend + 30.0)
	_surface.set_shader_parameter("keep_center", 1.0 if _channel_mode else 0.0)
	_water = _channel_sheet(ride) if _channel_mode else _river_sheet(ride)
	_water.visible = false
	if _channel_mode:
		var foot := _pours_at(ride)
		_races[0].global_position = ride.foot + Vector3(foot, _path_y(ride.sample_path(foot), foot) + 0.5, 0.0)
		return
	# Project reflected foam onto the actual sloping yard. No stage-owned
	# runtime lights can survive the Forward+ terrain handoff.
	var pool := GradientTexture2D.new()
	pool.fill = GradientTexture2D.FILL_RADIAL
	pool.fill_from = Vector2(0.5, 0.5)
	pool.fill_to = Vector2(0.5, 1.0)
	pool.gradient = Gradient.new()
	pool.gradient.colors = PackedColorArray([Color("63e6e2"), Color.BLACK])
	_reflection = Decal.new()
	_reflection.size = Vector3(18, 36, 26)
	_reflection.texture_emission = pool
	_reflection.emission_energy = 0.0
	_water.add_child(_reflection)
	var crown: Vector3 = ride.foot + Vector3(0.0, ride.rise, ride.run)
	_lake.global_transform = Transform3D(Basis.IDENTITY, crown + Vector3(0.0, -1.5, 92.0))
	var course := Basis(Vector3.UP, atan2(heading.x, heading.z))
	_spans.global_transform = Transform3D(course, crown + Vector3(0.0, -3.5, 10.0))
	_races[0].global_position = ride.foot + Vector3(0, 0, 9)
	_races[1].global_position = ride.foot + Vector3(0, ride.rise, ride.bend + 18.0)
	_races[2].global_position = crown


func _drop_reactor() -> void:
	if not is_instance_valid(warden):
		return
	var hero := warden.get_node_or_null("HeroWarden")
	if hero == null:
		return
	# Keep only the loose drum and its cage after combat removes the actor.
	var wreck := Node3D.new()
	landmark.add_child(wreck)
	wreck.global_position = warden.global_position
	for part in ["Drum", "CageL", "CageR", "WeakPoint", "Stack0", "Stack1", "Stack2"]:
		var source := hero.find_child(part, true, false) as MeshInstance3D
		if source == null:
			continue
		var piece := MeshInstance3D.new()
		piece.mesh = source.mesh
		# A killing blow from below can put the chase camera inside the falling drum.
		piece.visibility_range_begin = 8.0
		piece.visibility_range_begin_margin = 3.0
		piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		wreck.add_child(piece)
		piece.global_transform = source.global_transform
		for i in source.mesh.get_surface_count():
			piece.set_surface_override_material(i, source.get_active_material(i))
	var fall := wreck.create_tween()
	fall.tween_property(wreck, "global_position:y", -4.0, 1.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(wreck, "rotation:x", -1.3, 1.18)
	fall.tween_callback(wreck.queue_free)


func _restore_music() -> void:
	if _swell == null:
		return
	var music := AudioServer.get_bus_index("Music")
	if music >= 0:
		for i in AudioServer.get_bus_effect_count(music):
			if AudioServer.get_bus_effect(music, i) == _swell:
				AudioServer.remove_bus_effect(music, i)
				break
	_swell = null


func _exit_tree() -> void:
	_restore_music()


func bind_curtain(anchor: Node3D) -> void:
	_curtain = anchor
	_curtain.visible = _released


func jam_gates(seconds: float) -> void:
	if not _released:
		_jam = maxf(_jam, seconds)


func reset_gates() -> void:
	_jam = 0.0
	if is_instance_valid(_curtain):
		_curtain.visible = false
	_restore_music()
	for view in [_water, _pour]:
		if is_instance_valid(view):
			view.queue_free()
	for falls in _races:
		falls.visible = false
	if is_instance_valid(_lake):
		_lake.visible = false
		_spans.visible = false
	_released = false
	set_physics_process(true)
	openness = 0.0
	pose(null, 0.0)


func reflect_surge(at: Vector3, velocity: Vector3) -> void:
	if not is_instance_valid(_reflection):
		return
	var ahead := Vector3(velocity.x, 0, velocity.z).normalized()
	_reflection.global_position = at + ahead * 7.0 + Vector3.UP * 3.0
	_reflection.emission_energy = FlashGuard.emit(1.4) * smoothstep(BREAKTHROUGH, BREAKTHROUGH + 0.5, _elapsed) * (1.0 - smoothstep(BREAKTHROUGH + 1.5, BREAKTHROUGH + 3.2, _elapsed))


func _open_river(delta: float) -> void:
	var previous := _elapsed
	_elapsed += delta
	var sound = props.Anchor.WorldSound.audio
	if _channel_mode:
		# Wait 0.8 s (0.3 s bell blow-off + 0.5 s silence) with channel dry before opening and surging.
		if _elapsed < QUIET:
			return
		for k in leaves.size():
			var fraction := smoothstep(QUIET, QUIET + OPEN_SECONDS, _elapsed)
			var turn := Basis(Vector3.UP, (1.0 if k == 0 else -1.0) * OPEN_CHANNEL_RAD * lerpf(_start, 1.0, fraction))
			leaves[k].transform = rests[k] * Transform3D(turn, Vector3.ZERO)
		if previous < QUIET:
			openness = 1.0
			if is_instance_valid(sound):
				sound.play_at("ride_sheet", _water.global_position if is_instance_valid(_water) else leaves[0].global_position, 5.0, 1.0, "SFX", "sluice_gush_roar")
			if not _races.is_empty():
				_races[0].visible = true
		if is_instance_valid(_pour):
			_pour.material_override.set_shader_parameter("flow", smoothstep(QUIET, QUIET + 1.2, _elapsed))
		if _swell != null:
			_swell.volume_db = lerpf(-55.0, 0.0, smoothstep(QUIET, QUIET + 0.7, _elapsed))
			if _elapsed >= QUIET + 0.7:
				_restore_music()
		if is_instance_valid(_water):
			_water.visible = true
			_surface.set_shader_parameter("front", (_elapsed - QUIET) * 97.0)
		if _elapsed > QUIET + 4.0:
			set_physics_process(false)
		return
	for k in leaves.size():
		var start := QUIET + STAGGER * k
		if previous < start and _elapsed >= start and is_instance_valid(sound):
			sound.play_at("dam_leaf_clunk", leaves[k].global_position, 5.0, 0.91 + 0.08 * k, "SFX", "dam_leaf_clunk")
		var fraction := smoothstep(start, start + OPEN_SECONDS, _elapsed)
		var turn := Basis(Vector3.RIGHT, OPEN_RAD * lerpf(_start, 1.0, fraction))
		leaves[k].transform = rests[k] * Transform3D(turn, Vector3.ZERO)
	# The first wash comes down the apron and the climb starts behind it.
	if _elapsed >= BREAKTHROUGH and is_instance_valid(_water):
		_water.visible = true
		_surface.set_shader_parameter("front", (_elapsed - BREAKTHROUGH) * 97.0)
		if previous < BREAKTHROUGH and is_instance_valid(sound) and not _races.is_empty():
			sound.play_at("ride_sheet", _races[0].global_position, 5.0, 0.84, "SFX", "sluice_gush_roar")
	var surge := BREAKTHROUGH + CLIMB
	if _elapsed < surge:
		return
	openness = 1.0
	if previous < surge:
		if is_instance_valid(_curtain):
			_curtain.visible = true
		for falls in _races:
			falls.visible = true
		if is_instance_valid(sound) and not _races.is_empty(): sound.play_at("ride_sheet", _races[0].global_position, 5.0, 1.0, "SFX", "dam_surge_rush")
	if _swell != null:
		_swell.volume_db = lerpf(-55.0, 0.0, smoothstep(surge, surge + 0.7, _elapsed))
		if _elapsed >= surge + 0.7:
			_restore_music()
	if is_instance_valid(_water):
		_lake.visible = true
		_spans.visible = true
	if _elapsed > surge + 4.0:
		set_physics_process(false)


# Here and not in the physics step: an opened river stops stepping and goes on being drawn.
func _process(_delta: float) -> void:
	var lake: Material = _lake.material_override if is_instance_valid(_lake) else null
	for sheet in [_surface, _edge, lake]:
		if sheet != null:
			sheet.set_shader_parameter("motion", DamWater.motion())


func _physics_process(delta: float) -> void:
	if _released:
		_open_river(delta)
		return
	if not _has_reactor():
		_seek_left -= delta
		if _seek_left <= 0.0:
			_seek_left = SEEK_EVERY
			warden = find_reactor(get_tree(), landmark.global_position)
	var driver = _driver()
	if _jam > 0.0 and driver != null:
		driver.jam_gates(_jam)
		_jam = 0.0
	pose(driver, delta)


func pose(driver, delta: float) -> void:
	var open: bool = _released or (driver != null and driver.sheet_live())
	if open:
		openness = minf(1.0, openness + delta / OPEN_SECONDS)
	else:
		openness = maxf(0.0, openness - delta / CLOSE_SECONDS)
	var turn := Basis(Vector3.RIGHT, angle())
	for k in leaves.size():
		var posed := rests[k] * Transform3D(turn, Vector3.ZERO)
		if not posed.is_equal_approx(leaves[k].transform):
			leaves[k].transform = posed


func angle() -> float:
	return OPEN_RAD * smoothstep(0.0, 1.0, openness)


func _has_reactor() -> bool:
	return warden != null and is_instance_valid(warden) and warden.is_inside_tree() \
		and not (warden.has_method("is_dead") and warden.is_dead())


func _driver():
	if not _has_reactor():
		return null
	var driver = warden.get("mount_driver")
	return driver if driver != null and driver.has_method("sheet_live") else null


static func find_reactor(tree: SceneTree, at: Vector3) -> Node3D:
	if tree == null:
		return null
	var best: Node3D = null
	var best_d := INF
	for node in tree.get_nodes_in_group(Augments.ANCHOR_GROUP):
		if not node is Node3D or str(node.get("mounting")) != MOUNTING:
			continue
		var driver = node.get("mount_driver")
		if driver == null or not driver.has_method("sheet_live"):
			continue
		var p: Vector3 = (node as Node3D).global_position
		var d := Vector2(p.x - at.x, p.z - at.z).length()
		if d < best_d:
			best_d = d
			best = node
	return best


# Use the Warden's foam and chase-camera cutout on the two outer races.
# The rising centre is a single strip with distance along the stream in UV.y.
func _river_sheet(ride) -> MeshInstance3D:
	var bend: float = ride.bend
	var height: float = ride.rise
	var width: float = ride.width
	var path := PackedVector2Array([
		Vector2(ride.APRON, -3.1), Vector2(-34.0, -2.8), Vector2(-28.0, -1.1),
		Vector2(-20.0, -0.65), Vector2(0.0, 0.1), Vector2(9.0, 2.4),
		Vector2(17.5, 10.0), Vector2(23.0, 23.0), Vector2(bend, 40.0),
		Vector2(bend, height - 30.0), Vector2(bend + 2.0, height - 18.0),
		Vector2(bend + 6.0, height - 11.0), Vector2(bend + 12.0, height - 5.0),
		Vector2(bend + 20.0, height - 1.5), Vector2(bend + 29.0, height),
		Vector2(ride.run + 10.0, height)])
	var mesh := ArrayMesh.new()
	for edge in [false, true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var distance: float = ride.APRON
		for i in path.size():
			if i > 0:
				distance += path[i].distance_to(path[i - 1])
			var half := width * 0.5
			var xz := PackedFloat32Array([-half + 1.7, half - 1.7])
			if edge:
				xz = PackedFloat32Array([-half, -half + 1.7, half - 1.7, half])
			for j in xz.size():
				st.set_uv(Vector2(xz[j] / width + 0.5, distance))
				st.set_color(Color(0.1, 0.25, 0.6))
				st.add_vertex(Vector3(xz[j], path[i].y, path[i].x))
				if i > 0 and j % 2 == 1:
					var n := i * xz.size() + j
					var prev := n - xz.size()
					for index in [prev - 1, prev, n, n, n - 1, prev - 1]:
						st.add_index(index)
		st.set_material(_edge if edge else _surface)
		st.commit(mesh)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.name = "Spillway"
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landmark.add_child(view)
	view.global_transform = Transform3D(Basis.IDENTITY, ride.foot)
	return view


func _channel_sheet(ride) -> MeshInstance3D:
	var foot := _pours_at(ride)
	var path: PackedVector2Array = ride.sample_path(foot)
	_surface.set_shader_parameter("lands", Vector3(foot, 0.0, BOILS_M))
	_pour = _pour_sheet(ride, foot, _path_y(path, foot))
	return _sheet("ExitRiver", ride, path, path[0].x, _gate_half())


# How far downstream of the ride's foot the water comes down.
func _pours_at(ride) -> float:
	var hinges := (landmark.global_transform * rests[0]).origin.lerp((landmark.global_transform * rests[1]).origin, 0.5)
	return maxf((hinges.x if ride.axis == "x" else hinges.z) - (ride.foot.x if ride.axis == "x" else ride.foot.z), 0.0) + POUR_PAST_M


func _gate_half() -> float:
	return rests[0].origin.distance_to(rests[1].origin) * landmark.global_basis.get_scale().x * 0.5


# The water that falls from the housing across the open gates. trough_fall.gdshader explains what its vertices carry.
func _pour_sheet(ride, foot: float, lands_m: float) -> MeshInstance3D:
	const ACROSS := 12
	const DOWN := 10
	const THROWN_M := 0.9
	var top: float = rests[0].origin.y + leaves[0].get_aabb().end.y + landmark.global_position.y - ride.foot.y
	var half := _gate_half()
	var downstream: Vector3 = Vector3.RIGHT if ride.axis == "x" else Vector3.BACK
	var side := downstream.cross(Vector3.UP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in DOWN + 1:
		var share := float(i) / DOWN
		var fell: float = (top - lands_m) * share
		for j in ACROSS + 1:
			var x := lerpf(-1.0, 1.0, float(j) / ACROSS)
			st.set_uv(Vector2(x, fell))
			st.set_uv2(Vector2.ZERO)
			st.set_normal(downstream)
			st.add_vertex(downstream * (foot + THROWN_M * sqrt(share)) + side * x * half + Vector3.UP * (top - fell))
			if i > 0 and j > 0:
				var b := i * (ACROSS + 1) + j
				var a := b - ACROSS - 1
				for index in [a - 1, a, b, b, b - 1, a - 1]:
					st.add_index(index)
	var look := ShaderMaterial.new()
	look.shader = POUR
	look.set_shader_parameter("half_m", half)
	look.set_shader_parameter("stirred", 0.0)
	var view := MeshInstance3D.new()
	view.name = "GatePour"
	view.mesh = st.commit()
	view.material_override = look
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landmark.add_child(view)
	view.global_transform = Transform3D(Basis.IDENTITY, ride.foot)
	return view


# One strip of water along `path`, `mouth` wide on each side where it starts. river.gdshader explains what its vertices carry.
func _sheet(title: String, ride, path: PackedVector2Array, from: float, mouth := INF) -> MeshInstance3D:
	const ACROSS := 28
	const ROW_M := 2.0
	var middle := Curve2D.new()
	for p in path:
		middle.add_point(p)
	var length := middle.get_baked_length()
	var rows := ceili(length / ROW_M)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var downstream: Vector3 = Vector3.RIGHT if ride.axis == "x" else Vector3.BACK
	for i in rows + 1:
		var s := length * i / rows
		var at := middle.sample_baked(s)
		var way := (middle.sample_baked(minf(s + 1.0, length)) - middle.sample_baked(maxf(s - 1.0, 0.0))).normalized()
		var along := downstream * way.x + Vector3.UP * way.y
		var side := downstream.cross(Vector3.UP)
		var up := side.cross(along)
		var half := minf(ride.half_width_at(at.x), mouth + (at.x - path[0].x) * SPREADS)
		for j in ACROSS + 1:
			var x := lerpf(-half, half, float(j) / ACROSS)
			var place := downstream * at.x + Vector3.UP * at.y + side * x
			var deep: float = at.y - ride.bed(at.x, side.dot(Vector3(1, 0, 1)) * x, at.y - RACE_DEEP_M)
			st.set_uv(Vector2(from + s, x))
			st.set_uv2(Vector2(deep, minf(half - absf(x), maxf(deep, 0.0) * BANK_M_PER_M)))
			st.set_normal(up)
			st.set_tangent(Plane(along, 1.0))
			st.add_vertex(place)
			if i > 0 and j > 0:
				var b := i * (ACROSS + 1) + j
				var a := b - ACROSS - 1
				for index in [a - 1, a, b, b, b - 1, a - 1]:
					st.add_index(index)
	st.set_material(_surface)
	var view := MeshInstance3D.new()
	view.mesh = st.commit()
	view.name = title
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landmark.add_child(view)
	view.global_transform = Transform3D(Basis.IDENTITY, ride.foot)
	return view


func _path_y(path: PackedVector2Array, s: float) -> float:
	if path.is_empty():
		return 0.0
	for i in range(1, path.size()):
		if s <= path[i].x:
			var span := maxf(path[i].x - path[i - 1].x, 0.001)
			return lerpf(path[i - 1].y, path[i].y, clampf((s - path[i - 1].x) / span, 0.0, 1.0))
	return path[path.size() - 1].y


func _water_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = RIVER
	mat.set_shader_parameter("motion", DamWater.motion())
	return mat


# Beyond the crown only the timber deck is visible. Reuse the Flume's
# actual spans, without bringing its collision or rail triggers into play.
func _reservoir() -> void:
	var lake := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(390.0, 310.0)
	lake.mesh = plane
	lake.name = "Headwater"
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
uniform float motion;
void fragment() {
	vec2 uv = UV * vec2(390.0, 310.0);
	float t = TIME * motion;
	float swell = sin(uv.y * 1.45 + sin(uv.x * 0.36 + t) + t);
	float chop = sin(uv.x * 0.86 + uv.y * 2.3 - t * 1.3);
	float rim = pow(1.0 - max(0.0, dot(VIEW, NORMAL)), 3.0);
	float glint = smoothstep(1.48, 1.86, swell + chop);
	ALBEDO = mix(vec3(0.015,0.105,0.12), vec3(0.30,0.52,0.53), 0.12 + 0.07 * swell + 0.64 * rim);
	EMISSION = vec3(0.63, 0.73, 0.68) * glint * 0.42;
	NORMAL = normalize(NORMAL + vec3(0.02 * chop, 0.035 * swell, 0.0));
	ROUGHNESS = 0.31;
	ALPHA = (1.0 - smoothstep(0.38, 0.5, abs(UV.x - 0.5))) * smoothstep(0.0, 0.09, UV.y) * smoothstep(0.0, 0.09, 1.0 - UV.y);
}"""
	mat.set_shader_parameter("motion", DamWater.motion())
	lake.material_override = mat
	_lake = lake
	_spans = Node3D.new()
	for view in [_lake, _spans]:
		view.visible = false
		add_child(view)
	var scene: Node = load(SPAN).instantiate()
	var source := scene.find_child("flume_span_body", true, false) as MeshInstance3D
	if source != null:
		for i in 2:
			var span := MeshInstance3D.new()
			span.mesh = source.mesh
			for surface in span.mesh.get_surface_count():
				var original := span.mesh.surface_get_material(surface)
				if original != null and props.is_slot_role(original.resource_name):
					span.set_surface_override_material(surface, props.slot_material(original.resource_name))
			_spans.add_child(span)
			span.position = Vector3(0.0, -3.0, 120.0) * i
	scene.free()
