extends SceneTree

const T := preload("res://tests/support/t.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const PackRat := preload("res://src/combat/pack_rat.gd")
const Gear := preload("res://src/presentation/shell_break.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const Windups := preload("res://src/presentation/windup_rows.gd")
const Graphics := preload("res://src/presentation/graphics_preset.gd")
const Affixes := preload("res://src/combat/elite_affixes.gd")
const Horde := preload("res://src/combat/horde_pool.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const ShellBurst := preload("res://src/presentation/shell_burst.gd")

var _t := T.new("impact_roster_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var active := EnemyMotion.headless_idle
	var motion := EnemyMotion.motion_scale
	var preset := Graphics.current
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	for level in ["low", "high"]:
		Graphics.current = level
		_roster(level)
	_crests()
	_rat()
	for hz in [60, 90, 120]:
		_mask_flight(hz)
		_fall("kite_drone", 6.0, "Rotor", hz)
		_fall("burrower", -1.2, "Auger", hz)
		_fall("drill_crew", 1.6, "Auger", hz)
		_crowd(hz)
	_guards()
	Graphics.current = preset
	EnemyMotion.headless_idle = active
	EnemyMotion.motion_scale = motion
	quit(_t.verdict())


func _target() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var body := Node3D.new()
	stage.add_child(body)
	body.position = Vector3.UP * 1.5
	return body


func _roster(level: String) -> void:
	var kits := {}
	for kind: String in Windups.ROWS:
		var death: Dictionary = Windups.ROWS[kind].death
		var body := _target()
		if kind == "warden":
			# The boss already has separate, authored components.
			for i in 2:
				var part := MeshInstance3D.new()
				part.mesh = BoxMesh.new()
				body.add_child(part)
		else:
			var shell: Dictionary = death.get("shell", {})
			if not _t.check("a matching casing for " + kind, Gear.KITS.has(shell.get("kit", ""))):
				body.get_parent().free()
				continue
			kits[shell.kit] = true
		var wreck = EnemyMotion.scatter(body, kind, Vector3.ZERO, Callable(), 0.0, {"finish": ImpactLook.FINISH.arc})
		var intact := wreck != null and wreck.get_child_count() == EnemyMotion.part_count(death)
		var shapes := {}
		for part: MeshInstance3D in wreck.get_children():
			intact = intact and part.mesh != null and part.mesh.get_aabb().has_volume() and part.transform.is_finite()
			shapes[part.mesh] = true
		var spark := wreck.get_child(0).get_node_or_null("ShellBurst") as ShellBurst
		_t.check("%s %s keeps its budget and carries the spark through breakup" % [level, kind],
			intact and shapes.size() >= mini(2, int(death.parts)) and spark != null and spark.visible
			and spark.get_instance_shader_parameter("form") == ImpactLook.Form.SPARK)
		body.get_parent().free()
	# A machine that stays sheds what its people carry.
	for manner: String in OffShift.SHED:
		var shed: Dictionary = OffShift.SHED[manner]
		var body := _target()
		var wreck = EnemyMotion.scatter(body, "plated_brute", Vector3.ZERO, Callable(), 0.0, {"finish": ImpactLook.FINISH.arc, "shed": shed})
		_t.check("%s %s sheds its few parts" % [level, manner], wreck != null and wreck.get_child_count() >= mini(2, int(shed.parts)) and wreck.get_child_count() <= int(shed.parts))
		kits[shed.kit] = true
		body.get_parent().free()
	_t.eq("every casing is used on " + level, kits.size(), Gear.KITS.size())


func _rat() -> void:
	var live := PackRat.parts(ShaderMaterial.new())
	var body := _target()
	var wreck = EnemyMotion.scatter(body, "chaser", Vector3.FORWARD)
	var motor: ArrayMesh = wreck.get_node("Motor").mesh
	var colors: PackedColorArray = motor.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var blue := false
	var lacquer: Color = PackRat.PAINT[PackRat.BLUE].srgb_to_linear()
	for color in colors:
		if absf(color.r - lacquer.r) + absf(color.g - lacquer.g) + absf(color.b - lacquer.b) < 0.012:
			blue = true
			break
	_t.check("the motor's two races carry the same blue as the living rat", blue)
	var ears: Array = live[1].mesh.surface_get_arrays(0)
	var cursor := 0
	for ear in ["RightEar", "LeftEar"]:
		var mesh: ArrayMesh = wreck.get_node(ear).mesh
		var cut := mesh.surface_get_arrays(0)
		var delta: Vector3 = ears[Mesh.ARRAY_VERTEX][cursor] - cut[Mesh.ARRAY_VERTEX][0]
		var same := mesh.get_aabb().get_center().length() < 0.001
		for i in cut[Mesh.ARRAY_VERTEX].size():
			same = same and cursor < ears[Mesh.ARRAY_VERTEX].size() \
				and (cut[Mesh.ARRAY_VERTEX][i] + delta).is_equal_approx(ears[Mesh.ARRAY_VERTEX][cursor]) \
				and cut[Mesh.ARRAY_COLOR][i] == ears[Mesh.ARRAY_COLOR][cursor]
			cursor += 1
		_t.check(ear + " keeps its original dish and brass inlay on its own axle", same)
	_t.eq("the two dishes restore the whole fin", cursor, ears[Mesh.ARRAY_VERTEX].size())
	var mask: ArrayMesh = wreck.get_node("RatFace").mesh
	var eyes := _features(live[0].mesh, PackRat.GLASS)
	var sockets := _features(mask, PackRat.GLASS)
	var teeth := _features(live[0].mesh, PackRat.BONE)
	_t.check("the flying mask retains both lenses, teeth and highlights",
		eyes.size() > 12 and sockets.size() == eyes.size() and not teeth.is_empty()
		and _features(mask, PackRat.BONE) == teeth and mask.get_aabb().get_center().length() < 0.001)
	var dark := not sockets.is_empty()
	for socket in sockets:
		dark = dark and socket.a == 0.0 and socket.get_luminance() < 0.03
	for eye in eyes:
		dark = dark and eye.a > 0.9 and eye.get_luminance() > 0.55
	_t.check("only the separated lenses go dark", dark)
	_t.check("without a camera the eyes face back toward the strike", _detail_front(wreck.get_node("RatFace")).z > 0.0)
	body.get_parent().free()


func _mask_flight(hz: int) -> void:
	var body := _target()
	var camera := Camera3D.new()
	body.get_parent().add_child(camera)
	camera.position = Vector3(8.0, 5.0, 2.0)
	camera.make_current()
	var wreck = EnemyMotion.scatter(body, "chaser", Vector3.FORWARD)
	var face := wreck.get_node("RatFace") as MeshInstance3D
	var motor := wreck.get_node("Motor") as MeshInstance3D
	var before := face.basis
	var facing := {}
	for part in ["RatFace", "LeftEar", "RightEar"]:
		var view := wreck.get_node(part) as MeshInstance3D
		var eye := view.global_position.direction_to(camera.global_position)
		facing[part] = _detail_front(view).dot(eye)
	for tick in roundi(0.15 * hz):
		wreck._physics_process(1.0 / hz)
	var front := face.global_position.direction_to(camera.global_position)
	_t.check("the eyes roll clear of the motor on a side hit at %d Hz" % hz,
		facing.values().min() > 0.8 and _detail_front(face).dot(front) > 0.7 and not before.is_equal_approx(face.basis)
		and face.position.y > motor.position.y + 0.6 and face.position.distance_to(motor.position) > 1.5,
		"release %s, turn %.3f, offset %s" % [facing, _detail_front(face).dot(front), face.position - motor.position])
	body.get_parent().free()


# The outermost glass or brass vertex identifies the decorated side.
# Counting vertices instead would give the bevel more weight than the lens.
func _detail_front(view: MeshInstance3D) -> Vector3:
	var arrays := view.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var finish: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var mask := view.name == "RatFace"
	var depth := 0.0
	for i in points.size():
		var glass := floori(finish[i].y * PackRat.FINISHES.size()) == PackRat.GLASS
		var brass := paint[i].r > 0.45 and paint[i].g > 0.23 and paint[i].b < 0.17
		if (mask and glass) or (not mask and brass):
			if absf(points[i].z) > absf(depth):
				depth = points[i].z
	return view.global_basis.z.normalized() * signf(depth)


func _features(mesh: ArrayMesh, finish: int) -> PackedColorArray:
	var face := mesh.surface_get_arrays(0)
	var details := PackedColorArray()
	for i in face[Mesh.ARRAY_COLOR].size():
		var uv: Vector2 = face[Mesh.ARRAY_TEX_UV][i]
		var paint := floori(uv.y * PackRat.FINISHES.size())
		if paint == finish:
			details.append(face[Mesh.ARRAY_COLOR][i])
	return details


func _crests() -> void:
	for affix in Affixes.ROWS:
		var body := _target()
		var crest := Affixes.crown_mesh(affix)
		var wreck = EnemyMotion.scatter(body, "plated_brute", Vector3.RIGHT, Callable(), 0.0, {"crest": crest})
		var cut := wreck.get_node_or_null("AffixCrown") as MeshInstance3D
		_t.check(affix + " keeps the living crest on a separate arc", crest != null and cut != null
			and cut.mesh == crest and cut.position.y > wreck.get_child(0).position.y and wreck.get_child_count() == 7)
		body.get_parent().free()


func _fall(kind: String, height: float, piece: String, hz: int) -> void:
	var body := _target()
	body.position.y = height
	var slope := func(x: float, _z: float) -> float: return x * 0.13
	var wreck = EnemyMotion.scatter(body, kind, Vector3.RIGHT, slope, 0.0, {"finish": ImpactLook.FINISH.frost})
	var motor := wreck.get_child(0) as MeshInstance3D
	var burst := motor.get_node("ShellBurst") as ShellBurst
	var start := motor.global_position
	var landed := false
	var bounce := false
	var clear := true
	var puff := false
	var travel := false
	for tick in hz:
		wreck._physics_process(1.0 / hz)
		var y: float = motor.position.y - wreck.floor_at(motor)
		clear = clear and y >= -0.001
		if y < 0.001 and burst.get_instance_shader_parameter("dust"):
			landed = true
			var skid: Vector4 = burst.get_instance_shader_parameter("skid")
			travel = travel or (skid.x > 0.0 and is_equal_approx(skid.z, 0.13)
				and burst.get_instance_shader_parameter("form") == ImpactLook.Form.ICE)
			puff = puff or (burst.visible and absf(burst.global_position.y - slope.call(burst.global_position.x, burst.global_position.z)) < 0.001)
		elif landed:
			bounce = bounce or y > 0.04
	_t.check("%s %s lands, rebounds and kicks dust at %d Hz" % [kind, piece, hz],
		motor.name == piece and start.y > 0.0 and puff and bounce and clear and travel,
		"start %s, part %s, puff %s, bounce %s, clear %s, travel %s" % [start, motor.name, puff, bounce, clear, travel])
	body.get_parent().free()


func _crowd(hz: int) -> void:
	var body := _target()
	var stage := body.get_parent()
	var pool := Horde.new()
	pool.setup(stage)
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var data := {"elite": true, "crest": Affixes.crown_mesh("rail"), "finish": ImpactLook.FINISH.heat}
	EnemyMotion.scatter_crowd(pool, body, "plated_brute", Vector3.FORWARD, flat, Color.WHITE, data)
	var group := stage.get_node("CrowdWreckage")
	var wreck := group.get_node_or_null("DeathScatter")
	_t.check("the crowd keeps an elite crest within two parts at %d Hz" % hz,
		wreck != null and wreck.get_child_count() == 2 and wreck.has_node("AffixCrown"))
	EnemyMotion.scatter_crowd(pool, body, "kite_drone", Vector3.RIGHT, flat, Color.WHITE, data)
	var batch := stage.get_node("PooledDeathScatter") as MultiMeshInstance3D
	var paint := batch.material_override as ShaderMaterial
	_t.check("pooled panels keep the pilot visible at %d Hz" % hz,
		paint != null and ModelKit.uses_sightline(paint.shader))
	pool.step_scatter(1.0 / hz)
	var pair := batch.multimesh.visible_instance_count == 2
	for i in hz:
		pool.step_scatter(1.0 / hz)
	var plumes := group.get_children().filter(func(c): return c is ShellBurst and c.get_instance_shader_parameter("dust"))
	_t.check("a second kill shares a single ground kick at %d Hz" % hz, pair and plumes.size() == 1)
	var before := batch.multimesh.visible_instance_count
	EnemyMotion.scatter_crowd(pool, body, "splitter_pod", Vector3.RIGHT, flat, Color.WHITE, data)
	pool.step_scatter(1.0 / hz)
	_t.eq("a pod stays within its single fragment budget at %d Hz" % hz, batch.multimesh.visible_instance_count, before + 1)
	for i in 60:
		EnemyMotion.scatter_crowd(pool, body, "chaser", Vector3.RIGHT, flat, Color.WHITE, data)
	_t.check("a crowd keeps a bounded batch at %d Hz" % hz, batch.multimesh.instance_count == Horde.MAX_SCATTER_SHARDS
		and group.get_children().filter(func(c): return c is EnemyMotion).size() == 1
		and group.get_children().filter(func(c): return c is ShellBurst).size() == 2)
	pool.detach()
	_t.check("stage clear retires all the wreckage at %d Hz" % hz,
		stage.get_children().all(func(c): return c == body or c.is_queued_for_deletion()))
	stage.free()


func _guards() -> void:
	var body := _target()
	var wreck = EnemyMotion.scatter(body, "winch_drone", Vector3.RIGHT)
	_t.check("no invented floor under a flying wreck", not wreck.ground.is_valid() and wreck.rest == 0.0)
	EnemyMotion.motion_scale = 0.0
	var still = EnemyMotion.scatter(body, "drill_crew", Vector3.LEFT, func(_x, _z): return 0.0)
	_t.check("reduced motion suppresses the breakup flash and landing kick",
		not still.ground.is_valid() and still.get_child(0).get_child_count() == 0 and is_inf(EnemyMotion.split_time("drill_crew")))
	body.get_parent().free()
