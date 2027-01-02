extends SceneTree
# smoke: fixed-fps=60
# guards: src/world/near_plants.gd look_from
# guards: src/world/near_plants.gd move
# guards: src/world/near_plants.gd hold
# guards: src/world/flora.gd _batch_step
# guards: src/presentation/litter_kits.gd dress_batch
# guards: src/presentation/litter_kits.gd _flora_material

# Only the plants near the camera reach the card, and none is missing that the shader would show there.
# Headless nothing is drawn by itself, so each picture is asked for.
# What it would show is read from each step's own paint, as flora.gdshaderinc reads it.

const T := preload("res://tests/support/t.gd")
const Flora := preload("res://src/world/flora.gd")
const NearPlants := preload("res://src/world/near_plants.gd")
const Inset := preload("res://src/presentation/flourish_inset.gd")
const LitterKits := preload("res://src/presentation/litter_kits.gd")
const SHARED: ShaderInclude = preload("res://assets/shaders/flora.gdshaderinc")
const Parks := "res://assets/park/"

const KINDS := ["bunchgrass", "bunchgrass", "bunchgrass", "sagebrush", "rabbitbrush", "juniper"]
const STANDS := 6000
const FIELD_M := 500.0
const STOPS := 60
const BALL_M := 0.6
const MOST_SHARE := 0.25
const EYES_M := [3.0, 25.0, 60.0]		# the camera above loose tufts

var _t: T = T.new("near_plants_test")
var _rng := RandomNumberGenerator.new()
var _plants: Flora
var _eye := Camera3D.new()
var _other: Camera3D		# the one that is looked through, when it is not the player's
var _feet := {}		# species -> foot -> how it stands


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_cast")
func _run() -> void:
	_rng.seed = 5
	var land := Node3D.new()
	land.position = Vector3(300.0, 20.0, -200.0)
	root.add_child(land)
	root.add_child(_eye)
	_plants = Flora.build(land, _stands(), _ground)
	var steps := _near()
	_t.eq("every step that ends near is gathered", steps.map(func(step: NearPlants) -> String: return step.name),
			["bunchgrass_0", "bunchgrass_1", "bunchgrass_2", "sagebrush_0", "rabbitbrush_0", "rabbitbrush_1", "juniper_0"])

	var most := _walk("on the way")
	_t.check("few of a wide field's plants are handed over", most < MOST_SHARE, "at most %.0f %%" % (most * 100.0))
	_crush()
	_plants.hold_detail(2.4)
	RenderingServer.force_draw(false)
	var late := _near().filter(func(step: NearPlants) -> bool: return _look(step).missing > 0)
	_t.check("held further, they are there before the camera moves", late.is_empty(), str(late))
	_walk("with each step held further")
	_inset()
	land.free()
	_crowns()
	_t.check("the paint measures through the air, as the engine does", SHARED.code.contains("distance(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)"))
	_tufts()
	quit(_t.verdict())


func _ground(x: float, z: float, lift: float) -> Vector3:
	return Vector3(x, sin(x * 0.05) * 4.0 + lift, z)


func _stands() -> Array:
	var out := []
	for i in STANDS:
		var kind: String = KINDS[i % KINDS.size()]
		var stand := [kind, _rng.randf_range(-0.5, 0.5) * FIELD_M, _rng.randf_range(-0.5, 0.5) * FIELD_M, _rng.randf() * 360.0, _rng.randf_range(0.4, 1.3)]
		var foot := _ground(stand[1], stand[2], 0.0)
		_feet.get_or_add(kind, {})[foot] = Transform3D(Basis(Vector3.UP, deg_to_rad(stand[3])).scaled(Vector3.ONE * float(stand[4])), foot)
		out.append(stand)
	return out


func _near() -> Array:
	return _plants.get_children().filter(func(view: Node) -> bool: return view is NearPlants)


# Creeps, strides and jumps. Returns the largest share of the plants handed over at one stop.
func _walk(when: String) -> float:
	var wrong := {"missing": 0, "wrongly placed": 0, "twice": 0, "outside the box": 0}
	var first := ""
	var seen := 0
	var most := 0.0
	var at := Vector2.ZERO
	var way := Vector2.RIGHT
	for stop in STOPS:
		way = way.rotated(_rng.randf_range(-0.5, 0.5))
		at += way * [0.4, 0.7, 1.0, 3.0, 9.0][stop % 5]
		if stop % 12 == 11:
			at = Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)) * FIELD_M
		_eye.global_position = _plants.to_global(Vector3(at.x, [7.0, 12.0, 40.0][stop % 3], at.y))
		RenderingServer.force_draw(false)
		var handed := 0
		var all := 0
		for step: NearPlants in _near():
			var found := _look(step)
			for what: String in wrong:
				wrong[what] += found[what]
				if found[what] > 0 and first == "":
					first = ", first %s at stop %d" % [step.name, stop]
			seen += found.seen
			handed += step.multimesh.visible_instance_count
			all += step.plants()
		most = maxf(most, float(handed) / all)
	for what: String in wrong:
		_t.check("%s: no plant in reach is %s" % [when, what], wrong[what] == 0 and seen > 1000, "%d of %d%s" % [wrong[what], seen, first])
	return most


# A boss's picture in the corner has its own camera, far from the player's.
func _inset() -> void:
	var subject := Node3D.new()
	_plants.add_child(subject)
	subject.position = _ground(-180.0, 150.0, 0.0)
	_eye.global_position = _plants.to_global(_ground(190.0, -170.0, 5.0))
	var inset := Inset.new()
	root.add_child(inset)
	inset.frame(subject, subject.global_position, _eye.global_position, Vector2(64.0, 64.0), 2)
	_other = inset.find_children("*", "Camera3D", true, false)[0]
	RenderingServer.force_draw(false)
	var short := _near().filter(func(step: NearPlants) -> bool: return _look(step).missing > 0 or _look(step).twice > 0)
	_t.check("the plants round a boss stand in its picture", short.is_empty(), str(short))
	_other = null
	short = _near().filter(func(step: NearPlants) -> bool: return _look(step).missing > 0)
	_t.check("and the player's own stay", short.is_empty(), str(short))
	inset.free()


# What the step hands over against every plant its paint would show.
func _look(step: NearPlants) -> Dictionary:
	var out := {"missing": 0, "wrongly placed": 0, "twice": 0, "outside the box": 0, "seen": 0}
	var handed := _handed(step)
	out["twice"] = maxi(0, step.multimesh.visible_instance_count - handed.size())
	var paint := step.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	var from := _fade(paint, "near_fade").x
	var to := _fade(paint, "far_fade").y
	var feet: Dictionary = _feet[String(step.name).rsplit("_", true, 1)[0]]
	var size := step.multimesh.mesh.get_aabb()
	for foot: Vector3 in feet:
		var stands := _plants.to_global(foot)
		var far := _eye.global_position.distance_to(stands)
		if _other != null:
			far = _other.global_position.distance_to(stands)
		if far <= from or far >= to:
			continue
		out.seen += 1
		if not handed.has(foot):
			out["missing"] += 1
			continue
		out["wrongly placed"] += int(not (handed[foot] as Transform3D).is_equal_approx(feet[foot]))
		out["outside the box"] += int(not step.custom_aabb.encloses((feet[foot] as Transform3D) * size))
	return out


func _handed(step: NearPlants) -> Dictionary:
	var rows := step.multimesh.buffer
	var out := {}
	for o in range(0, step.multimesh.visible_instance_count * 12, 12):
		var foot := Vector3(rows[o + 3], rows[o + 7], rows[o + 11])
		out[foot] = Transform3D(Vector3(rows[o], rows[o + 4], rows[o + 8]), Vector3(rows[o + 1], rows[o + 5], rows[o + 9]),
				Vector3(rows[o + 2], rows[o + 6], rows[o + 10]), foot)
	return out


static func _fade(paint: ShaderMaterial, which: String) -> Vector2:
	var across: Variant = paint.get_shader_parameter(which)
	return across if across is Vector2 else Vector2(-2.0, -1.0)


# A ball breaks a shrub before a camera that stands still.
func _crush() -> void:
	for kind: String in ["sagebrush", "rabbitbrush"]:
		var foot: Vector3 = _feet[kind].keys()[7]
		_eye.global_position = _plants.to_global(foot + Vector3(3.0, 2.0, 0.0))
		RenderingServer.force_draw(false)
		var broken := _plants.roll_through(foot + Vector3.UP * BALL_M, BALL_M, Vector3(30.0, 0.0, 0.0))
		for down in broken:
			for other: String in _feet:
				if _feet[other].has(down):
					_feet[other][down] = (_feet[other][down] as Transform3D) * Transform3D(Basis.from_scale(Flora.CRUSHED), Vector3.ZERO)
		RenderingServer.force_draw(false)
		var step := _plants.get_node(kind + "_0") as NearPlants
		var lies: Transform3D = _handed(step).get(foot, Transform3D())
		_t.check("a crushed %s lies flat at once" % kind, foot in broken and lies.is_equal_approx(_feet[kind][foot]), "%.2f high" % lies.basis.y.length())


# No park's gathered plant stands out further than the box allows for.
func _crowns() -> void:
	var over := []
	var looked := 0
	for park in DirAccess.get_directories_at(Parks):
		var file := Parks + park + "/flora.json"
		if not FileAccess.file_exists(file):
			continue
		var many := {}
		var size := {}
		for stand: Array in JSON.parse_string(FileAccess.get_file_as_string(file)):
			many[stand[0]] = many.get(stand[0], 0) + 1
			size[stand[0]] = maxf(size.get(stand[0], 0.0), stand[4])
		for kind: String in many:
			if many[kind] < Flora.NEAR_MANY or float(Flora.Rows.SPECIES[kind].reach[0]) > Flora.NEAR_STEP_M:
				continue
			looked += 1
			var box := Flora.plant_mesh(kind, 0).get_aabb()
			var out := maxf(box.end.y, maxf(-box.position.y, maxf(Vector2(box.position.x, box.position.z).length(), Vector2(box.end.x, box.end.z).length())))
			if out * float(size[kind]) > NearPlants.CROWN_M:
				over.append("%s %s %.1f m" % [park, kind, out * float(size[kind])])
	_t.check("no park's plant stands out of its box", over.is_empty() and looked > 5, "%d looked at %s" % [looked, over])


func _tufts() -> void:
	for id: String in LitterKits.TUFT_REACH:
		var steps := LitterKits.steps_of(id)
		var ends := -1.0
		var gaps := []
		var meshes := {}
		for k in steps:
			var mesh := LitterKits.load_mesh(id, k)
			meshes[mesh.get_faces().size()] = true
			for i in mesh.get_surface_count():
				var paint := mesh.surface_get_material(i) as ShaderMaterial
				var comes := _fade(paint, "near_fade")
				if k == 0 and comes.y > 0.0 or k > 0 and comes != _fade(LitterKits.load_mesh(id, k - 1).surface_get_material(0), "far_fade"):
					gaps.append("step %d surface %d" % [k, i])
			ends = _fade(mesh.surface_get_material(0), "far_fade").y
		_t.check("%s: each step comes as the one before it goes" % id, gaps.is_empty() and ends > 90.0, str(gaps))
		_t.eq("%s: each step is its own mesh" % id, meshes.size(), steps)
		_t.eq("%s: no cell is dropped while a tuft in it shows" % id, _dropped(id, steps), [])


# Cells of one tuft, of two in far corners and of many, looked at from all round.
func _dropped(id: String, steps: int) -> Array:
	var out := []
	for many in [1, 2, 12]:
		var buffer := PackedFloat32Array()
		var feet: Array[Vector3] = []
		for i in many:
			var foot := Vector3(_rng.randf(), 0.0, _rng.randf()) * LitterKits.TUFT_CELL_M
			if many == 2:
				foot = Vector3(i, 0.0, i) * LitterKits.TUFT_CELL_M
			feet.append(foot)
			buffer.append_array([1.0, 0.0, 0.0, foot.x, 0.0, 1.0, 0.0, foot.y, 0.0, 0.0, 1.0, foot.z])
		for k in steps:
			var view := MultiMeshInstance3D.new()
			view.set_meta("instance_buffer", buffer)
			LitterKits.dress_batch(id, view, k)
			var mesh := LitterKits.load_mesh(id, k)
			var paint := mesh.surface_get_material(0) as ShaderMaterial
			# The engine measures to the middle of the drawn box.
			var box := Transform3D(Basis.IDENTITY, feet[0]) * mesh.get_aabb()
			for foot in feet:
				box = box.merge(Transform3D(Basis.IDENTITY, foot) * mesh.get_aabb())
			for turn in 48:
				for far in range(0, 390):
					@warning_ignore("integer_division")
					var eye := box.get_center() + Vector3(far / 3, 0.0, 0.0).rotated(Vector3.UP, turn * TAU / 48.0)
					eye.y = EYES_M[far % 3]
					var to_cell := eye.distance_to(box.get_center())
					if to_cell >= view.visibility_range_begin and (view.visibility_range_end == 0.0 or to_cell <= view.visibility_range_end):
						continue
					for foot in feet:
						var off := eye.distance_to(foot)
						if off > _fade(paint, "near_fade").x and off < _fade(paint, "far_fade").y:
							var found := "step %d of %d tufts" % [k, many]
							if found not in out:
								out.append(found)
			view.free()
	return out
