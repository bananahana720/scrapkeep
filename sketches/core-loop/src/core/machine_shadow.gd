extends VisualInstance3D

# Casts a machine's shadow in place of its skin, from a shape of its own. The skin is cut into hundreds of hard-edged
# pieces, so its steps of detail cannot join across an edge and stay heavy. A shadow needs no edges, paint or glass: here
# the points are joined first, and the steps come out about twice as true for the same triangles.
# It is no GeometryInstance3D on purpose: whoever gathers a machine's drawn parts, to hide, paint or break them, must not
# find a second body.

# How much sooner than for anything that is seen the engine takes the next step.
const SOONER := 0.1
# Points nearer to each other than this, on the same bone, become one.
const JOIN_M := 0.0005
const SPLIT_DEG := 60.0
const LINK := "casts_for_it"

var _shape: Shape
var _casts := true


# What all machines of a kind share. Making it takes longer than a picture has, so another thread does.
class Shape extends RefCounted:
	var _mesh: ArrayMesh
	var _steps: ImporterMesh
	var _task := -1

	func _init(whole: Mesh, surface := 0) -> void:
		_task = WorkerThreadPool.add_task(_join.bind(whole.surface_get_arrays(surface)))

	# Null until it is made. The graphics card gets it here, on the thread that asks.
	func mesh() -> ArrayMesh:
		if _mesh == null and WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_mesh = _steps.get_mesh()
			_steps = null
		return _mesh

	# The same outline as only a shadow can use it: points, bones and steps of detail, no normals, paint or glass.
	func _join(was: Array) -> void:
		var points: PackedVector3Array = was[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = was[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = was[Mesh.ARRAY_WEIGHTS]
		var per := floori(float(bones.size()) / points.size())
		var seen := {}
		var into := PackedInt32Array()
		var new_points := PackedVector3Array()
		var new_bones := PackedInt32Array()
		var new_weights := PackedFloat32Array()
		for i in points.size():
			var key := [points[i].snappedf(JOIN_M), bones[i * per]]
			if not seen.has(key):
				seen[key] = new_points.size()
				new_points.append(points[i])
				new_bones.append_array(bones.slice(i * per, i * per + per))
				new_weights.append_array(weights.slice(i * per, i * per + per))
			into.append(seen[key])
		var new_index := PackedInt32Array()
		var index: PackedInt32Array = was[Mesh.ARRAY_INDEX]
		for j in range(0, index.size(), 3):
			var a := into[index[j]]
			var b := into[index[j + 1]]
			var c := into[index[j + 2]]
			if a != b and b != c and a != c:
				new_index.append_array([a, b, c])
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = new_points
		made[Mesh.ARRAY_BONES] = new_bones
		made[Mesh.ARRAY_WEIGHTS] = new_weights
		made[Mesh.ARRAY_INDEX] = new_index
		var steps := ImporterMesh.new()
		steps.add_surface(Mesh.PRIMITIVE_TRIANGLES, made)
		steps.generate_lods(SPLIT_DEG, 0.0, [])
		_steps = steps


static func stand_in(skin: MeshInstance3D, shape: Shape) -> void:
	var body := new()
	body.name = "MachineShadow"
	body._shape = shape
	# A machine may come while the game is held, and its shape is made all the same.
	body.process_mode = PROCESS_MODE_ALWAYS
	skin.add_child(body)
	skin.set_meta(LINK, body)
	body._dress()


# The skin has found its bones by now: it enters the tree before its children.
func _enter_tree() -> void:
	var bones := (get_parent() as MeshInstance3D).get_skin_reference()
	if bones != null:
		RenderingServer.instance_attach_skeleton(get_instance(), bones.get_skeleton())


func _process(_delta: float) -> void:
	_dress()


# The skin casts its own shadow until the shape is there.
func _dress() -> void:
	var mesh := _shape.mesh()
	set_process(mesh == null)
	if mesh == null:
		return
	set_base(mesh.get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(get_instance(), RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	RenderingServer.instance_geometry_set_lod_bias(get_instance(), SOONER)
	get_parent().set_meta("no_shadow", true)
	_cast(_casts)


func _cast(on: bool) -> void:
	_casts = on
	visible = on
	var own := on and not get_base().is_valid()
	(get_parent() as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if own else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Whoever turns a part's shadow on or off calls this. True when something else casts for the part.
static func turn(part: GeometryInstance3D, on: bool) -> bool:
	var body := of(part)
	if body != null:
		body._cast(on)
	return body != null


static func of(part: Node) -> VisualInstance3D:
	var body: Variant = part.get_meta(LINK) if part.has_meta(LINK) else null
	return body if is_instance_valid(body) else null


# Whether a drawn part has a shadow, its own or one cast for it.
static func shades(part: GeometryInstance3D) -> bool:
	var body := of(part)
	return part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or body != null and body.visible
