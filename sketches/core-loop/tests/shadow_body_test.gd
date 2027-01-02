@warning_ignore_start("return_value_discarded")
extends SceneTree

# The hand-built ball and its pilot cast their shadow through a plain hidden body beside each part, never themselves.
# That body stands, bends and blows as its part does, is never drawn, and is thinned out by the engine's own steps of detail.
# PLANT --plant-cast -> [pylon_engineer: no part casts by itself]
# PLANT --plant-bodiless -> [pylon_engineer: each part has one body]
# PLANT --plant-stray -> [pylon_engineer: each body follows its part]
# PLANT --plant-drawn -> [pylon_engineer: no body is drawn]
# PLANT --plant-loose-coat -> [pylon_engineer: the coat is held inside the ball]
# PLANT --plant-whole -> [pylon_engineer: each large body has lower steps of detail]
# The coat each part wears in sight gets coarser from afar too, by whole layers, and never without the skin under it.
# PLANT --plant-bald -> [pylon_engineer: fur thins out by whole layers and keeps its skin]
# PLANT --plant-heavy -> [pylon_engineer: the shadow is cheap at play distance]

const CraftBall := preload("res://src/presentation/craft_ball.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Mood := preload("res://src/presentation/craft_mood.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const ShadowBody := preload("res://src/presentation/shadow_body.gd")
const StillLake := preload("res://src/presentation/still_lake.gd")
const Surface := preload("res://src/presentation/character_surface.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Wind := preload("res://src/presentation/craft_wind.gd")
const T := preload("res://tests/support/t.gd")

# Away from the middle of the world, so that a coat nobody tells where the ball is shows.
const AT := Vector3(3.0, 2.0, 1.0)
const PLAY_M := 7.5
# The engine takes a step of detail while its error is smaller than this share of the distance.
const ERROR_SHARE := 0.00164
# A surface this small may come without lower steps.
const SMALL := 500
# 16 900 to 24 600 by pilot. The parts themselves would cast 103 000 to 259 000.
const MOST_TRIANGLES := 26000
const LEAST_PARTS := 9
const LEAST_IDLE := 8
const RACE_MPS := 30.0
const SHAPE := "blink"

var t := T.new("shadow_body_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var painter := HeroAssets.new()
	root.add_child(painter)
	var tuning := Tuning.new()
	tuning.apply_args(PackedStringArray(["--ball-look=" + CraftBall.LOOK]))
	painter.ctx = {"tuning": tuning}
	for pilot: String in CraftBall.KITS:
		var ball := Node3D.new()
		ball.position = AT
		root.add_child(ball)
		var rolling := Node3D.new()
		ball.add_child(rolling)
		var pod: Node3D = painter.fit_shell_into(rolling, pilot, "", 1, {"class": Color.WHITE}, ball).pod
		var figure: Node3D = painter.fit_pilot_into(pod, pilot, Color.WHITE).pilot
		var craft: CraftBall = pod.get_node(CraftBall.NODE_NAME)
		craft.settle()
		_look(pilot, craft, figure)
		ball.free()
	painter.free()
	quit(t.verdict())


func _look(pilot: String, craft: CraftBall, figure: Node3D) -> void:
	var parts := (_views(craft) + _views(figure)).filter(func(view: MeshInstance3D) -> bool: return view.name != ShadowBody.NODE_NAME)
	_plant(parts)
	var casting := parts.filter(func(part: MeshInstance3D) -> bool: return part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	t.check("%s: no part casts by itself" % pilot, parts.size() >= LEAST_PARTS and casting.is_empty(), "%d parts, casting: %s" % [parts.size(), _names(casting)])
	var odd := parts.filter(func(part: MeshInstance3D) -> bool: return _bodies(part).size() != 1)
	t.check("%s: each part has one body" % pilot, odd.is_empty(), _names(odd))
	var pairs := parts.filter(func(part: MeshInstance3D) -> bool: return part not in odd).map(func(part: MeshInstance3D) -> Array: return [part, _bodies(part)[0]])
	var astray := pairs.map(func(pair: Array) -> String: return _astray(pair[0], pair[1])).filter(func(why: String) -> bool: return why != "")
	t.check("%s: each body follows its part" % pilot, astray.is_empty(), ", ".join(astray))
	var drawn := pairs.filter(func(pair: Array) -> bool: return pair[1].cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	t.check("%s: no body is drawn" % pilot, drawn.is_empty(), _names(drawn.map(func(pair: Array) -> Node: return pair[0])))
	var mirrored := pairs.filter(func(pair: Array) -> bool: return StillLake.mirrors(pair[1]))
	t.check("%s: still water shows no body" % pilot, mirrored.is_empty() and parts.any(StillLake.mirrors), _names(mirrored.map(func(pair: Array) -> Node: return pair[0])))
	var whole: Array[String] = []
	var sum := 0
	for pair: Array in pairs:
		var body: ShadowBody = pair[1]
		for i: int in body.mesh.get_surface_count():
			var steps := _steps(body, i)
			sum += _triangles_at(body, steps, PLAY_M)
			if steps.size() == 1 and steps[0].y > SMALL:
				whole.append("%s %d" % [pair[0].name, i])
	t.check("%s: each large body has lower steps of detail" % pilot, whole.is_empty(), ", ".join(whole))
	t.check("%s: the shadow is cheap at play distance" % pilot, sum > 0 and sum <= MOST_TRIANGLES, "%d triangles at %.1f m, at most %d" % [sum, PLAY_M, MOST_TRIANGLES])
	_look_at_steps(pilot, pairs)
	_look_at_coats(pilot, pairs, figure)


# The body wears the mesh as it was imported, so it tells what the fur of its part was grown from.
func _look_at_steps(pilot: String, pairs: Array) -> void:
	var wrong: Array[String] = []
	var furs := 0
	for pair: Array in pairs:
		var part: MeshInstance3D = pair[0]
		for i: int in part.mesh.get_surface_count():
			var hair := part.get_surface_override_material(i) as ShaderMaterial
			var furry := hair != null and hair.shader == Surface.FUR
			furs += int(furry)
			var why := _bald(part.mesh, pair[1].mesh, i) if furry else "" if _steps(part, i) == _steps(pair[1], i) else "lost its steps"
			if why != "":
				wrong.append("%s %d %s" % [part.name, i, why])
	t.check("%s: fur thins out by whole layers and keeps its skin" % pilot, furs > 0 and wrong.is_empty(), "%d furs %s" % [furs, ", ".join(wrong)])


# What is wrong with the steps of a grown fur, or "".
static func _bald(grown: Mesh, skin: Mesh, surface: int) -> String:
	var skins := _indices(skin, surface)
	var count: int = RenderingServer.mesh_get_surface(skin.get_rid(), surface).vertex_count
	var steps := _indices(grown, surface)
	if T.plant_active("--plant-bald"):
		var last: PackedInt32Array = steps[-1][1]
		var plainest: PackedInt32Array = skins[-1][1]
		last.resize(last.size() - plainest.size())
		steps[-1][1] = last
	if steps.size() <= skins.size():
		return "has no steps of fewer layers"
	var before := 0
	for step: Array in steps:
		var error: float = step[0]
		var index: PackedInt32Array = step[1]
		# The plainest skin that is no further out of true than this step.
		var under: PackedInt32Array = skins.filter(func(one: Array) -> bool: return one[0] <= error)[-1][1]
		var layers := _layers(index, under, count)
		if layers.is_empty() or layers[-1] != Surface.LAYERS:
			return "at %.4f m: layers %s, not whole down to the skin" % [error, layers]
		if before == 0 and layers != range(Surface.LAYERS + 1):
			return "close up: layers %s" % [layers]
		if before > 0 and index.size() >= before:
			return "at %.4f m: no fewer triangles" % error
		before = index.size()
		for k in range(1, layers.size()):
			var gap: float = (layers[k] - layers[k - 1]) * Surface.LONGEST / Surface.LAYERS
			if gap <= 0.0 or (error > 0.0 and gap > error + 0.00001):
				return "at %.4f m: layers %.4f m apart" % [error, gap]
	return ""


# Which copies of this skin the triangles are, in order. Empty if any is not whole.
static func _layers(index: PackedInt32Array, skin: PackedInt32Array, count: int) -> Array:
	var out := []
	var size := skin.size()
	if index.size() % size != 0:
		return []
	for from in range(0, index.size(), size):
		var lift := index[from] - skin[0]
		if lift % count != 0 or lift < 0 or lift > Surface.LAYERS * count:
			return []
		for i in size:
			if index[from + i] != skin[i] + lift:
				return []
		@warning_ignore("integer_division")
		out.append(lift / count)
	return out


# The surface whole and then each lower step: how far it is off, and its indices.
static func _indices(mesh: Mesh, surface: int) -> Array:
	var held := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var out := [[0.0, _unpack(held.index_data, held.vertex_count)]]
	for step: Dictionary in held.get("lods", []):
		out.append([step.edge_length, _unpack(step.index_data, held.vertex_count)])
	return out


static func _unpack(data: PackedByteArray, vertices: int) -> PackedInt32Array:
	if vertices > 65536:
		return data.to_int32_array()
	var out := PackedInt32Array()
	@warning_ignore("integer_division")
	out.resize(data.size() / 2)
	for i in out.size():
		out[i] = data.decode_u16(i * 2)
	return out


func _look_at_coats(pilot: String, pairs: Array, figure: Node3D) -> void:
	var idle := pairs.filter(func(pair: Array) -> bool: return _idle(pair[1]))
	t.check("%s: a body with nothing to copy costs no script time" % pilot, idle.size() >= LEAST_IDLE, "%d of %d idle" % [idle.size(), pairs.size()])
	PilotReactions.apply_morph_weights(figure, {SHAPE: 1.0})
	_pass_a_frame(pairs)
	var shaped := pairs.filter(func(pair: Array) -> bool: return _shape(pair[0]) >= 0)
	t.check("%s: the body takes the face of its part" % pilot, not shaped.is_empty() and shaped.all(func(pair: Array) -> bool: return _blinks(pair[1])))
	for wind: Wind in figure.find_children(Wind.NODE_NAME, "SkeletonModifier3D", true, false):
		wind.step(1.0, Vector3.FORWARD * RACE_MPS)
	_pass_a_frame(pairs)
	var loose := 0
	var still := 0
	var coats := 0
	for pair: Array in pairs:
		var part: MeshInstance3D = pair[0]
		var body: ShadowBody = pair[1]
		for i: int in body.mesh.get_surface_count():
			var hair := part.get_surface_override_material(i) as ShaderMaterial
			if hair == null or hair.shader != Surface.FUR:
				continue
			var coat := body.get_surface_override_material(i) as ShaderMaterial
			coats += 1
			loose += int(coat.shader != Surface.FUR_SHADOW or coat.get_shader_parameter("middle") != AT or coat.get_shader_parameter("reach") != CraftBall.PILOT_REACH)
			still += int(coat.get_shader_parameter("drift") != hair.get_shader_parameter("drift"))
	t.check("%s: the coat is held inside the ball" % pilot, coats > 0 and loose == 0, "%d of %d coats loose" % [loose, coats])
	t.check("%s: the coat blows with the fur" % pilot, coats > 0 and still == 0, "%d of %d coats stand still" % [still, coats])
	# Only a pilot with ears and scarf tails that are shapes has a mood.
	for mood: Mood in figure.find_children(Mood.NODE_NAME, "SkeletonModifier3D", true, false):
		mood.step(1.0, RACE_MPS, 1.0)
		_pass_a_frame(pairs)
		var stiff: Array[String] = []
		for pair: Array in shaped:
			var part: MeshInstance3D = pair[0]
			var body: ShadowBody = pair[1]
			for shape: int in part.get_blend_shape_count():
				if not is_equal_approx(part.get_blend_shape_value(shape), body.get_blend_shape_value(shape)):
					stiff.append((part.mesh as ArrayMesh).get_blend_shape_name(shape))
		t.check("%s: ears and scarf tails fly in the shadow too" % pilot, not shaped.is_empty() and stiff.is_empty(), ", ".join(stiff))


static func _shape(view: MeshInstance3D) -> int:
	return view.find_blend_shape_by_name(SHAPE)


static func _blinks(body: ShadowBody) -> bool:
	return body.get_blend_shape_value(_shape(body)) == 1.0


static func _idle(body: ShadowBody) -> bool:
	return not body.is_processing()


# What the engine does each frame for a body that asked for it.
static func _pass_a_frame(pairs: Array) -> void:
	for pair: Array in pairs:
		var body: ShadowBody = pair[1]
		if body.is_processing():
			body.follow()


func _plant(parts: Array) -> void:
	var gun: MeshInstance3D = parts.filter(func(part: MeshInstance3D) -> bool: return part.name == &"Gun")[0]
	var body: MeshInstance3D = gun.get_node(NodePath(ShadowBody.NODE_NAME))
	if T.plant_active("--plant-cast"):
		gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if T.plant_active("--plant-stray"):
		body.position.x += 0.1
	if T.plant_active("--plant-drawn"):
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if T.plant_active("--plant-whole"):
		var bare := ArrayMesh.new()
		bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, gun.mesh.surface_get_arrays(0))
		body.mesh = bare
	if T.plant_active("--plant-bodiless"):
		body.free()
	for part: MeshInstance3D in parts:
		var own := part.get_node_or_null(NodePath(ShadowBody.NODE_NAME)) as MeshInstance3D
		if own == null:
			continue
		if T.plant_active("--plant-heavy"):
			own.lod_bias = 1.0
		for i in own.mesh.get_surface_count():
			var coat := own.get_surface_override_material(i) as ShaderMaterial
			if coat.shader == Surface.FUR_SHADOW and T.plant_active("--plant-loose-coat"):
				coat.set_shader_parameter("middle", Vector3.ZERO)


static func _views(under: Node) -> Array:
	return under.find_children("*", "MeshInstance3D", true, false)


static func _names(nodes: Array) -> String:
	return ", ".join(nodes.map(func(node: Node) -> String: return String(node.name)))


static func _bodies(part: Node) -> Array:
	return part.get_children().filter(func(child: Node) -> bool: return child is ShadowBody)


# Why this body would not stand where its part does, or "". The part is hidden for a moment: its shadow has to go too.
static func _astray(part: MeshInstance3D, body: MeshInstance3D) -> String:
	var why: Array[String] = []
	if body.skin != part.skin or body.get_node_or_null(body.skeleton) != part.get_node_or_null(part.skeleton):
		why.append("bones")
	if part.skin != null and not body.get_node_or_null(body.skeleton) is Skeleton3D:
		why.append("no bones")
	if not body.global_transform.is_equal_approx(part.global_transform) or body.top_level:
		why.append("place")
	if body.layers != part.layers:
		why.append("layers")
	var was := part.visible
	var seen := body.is_visible_in_tree() == part.is_visible_in_tree()
	part.visible = false
	if not seen or body.is_visible_in_tree():
		why.append("visibility")
	part.visible = was
	return "" if why.is_empty() else "%s (%s)" % [part.name, " ".join(why)]


# The surface whole and then each lower step: x is how far it is off, y its triangles.
static func _steps(view: MeshInstance3D, surface: int) -> Array[Vector2]:
	var held := RenderingServer.mesh_get_surface(view.mesh.get_rid(), surface)
	var out: Array[Vector2] = [Vector2(0.0, held.index_count / 3.0)]
	var bytes := 2 if held.vertex_count <= 65536 else 4
	for step: Dictionary in held.get("lods", []):
		var data: PackedByteArray = step.index_data
		out.append(Vector2(step.edge_length, data.size() / (bytes * 3.0)))
	return out


static func _triangles_at(view: MeshInstance3D, steps: Array[Vector2], metres: float) -> int:
	var size := view.global_basis.get_scale()
	var drawn := 0
	for step in steps:
		if step.x * view.lod_bias * maxf(size.x, maxf(size.y, size.z)) > metres * ERROR_SHARE:
			break
		drawn = int(step.y)
	return drawn
