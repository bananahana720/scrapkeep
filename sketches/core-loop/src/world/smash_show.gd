extends Node3D

# How the things in smash_groups.gd look when they break: threads that snap and whip back, a frame that topples the
# way you roll, dye that runs over the deck in your colour, a lid that swings down. Pictures only, no collision.

const Bodies := preload("res://src/world/enemy_camp_bodies.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const NET := preload("res://assets/materials/highdraft/sky_net.gdshader")
const DYE := preload("res://assets/materials/highdraft/dye_run.gdshader")

const WORLD := 3
const DIR := "res://assets/models/world_three/"
# "lies": the part of a whole model that topples and stays. Pieces without it swap to a broken model.
const LOOKS := {
	"warp_frame": {"model": "hd_warp_frame", "lies": "Base", "drops": "Threads"},
	"dye_vat": {"model": "isle_dye_vat", "broken": "isle_dye_vat_broken", "dyed": "Dye"},
}
const SEEN_M := 340.0
const THREADS := 13
const THREAD_SPAN_M := 4.3
const THREAD_LOW_M := 0.6
const THREAD_HIGH_M := 8.5
const THREAD_M := 0.07
const SNAP_S := 0.85
const TOPPLE_S := 0.6
const TOPPLE_RAD := 1.52
const TOPPLE_SINK_M := 0.35
const TOPPLE_SLIDE_M := 4.0
const YARN_M := 0.13
const YARN_FROM_M := 8.9
const YARN_TO_M := 6.6
const YARN_BACK_S := 0.35
const DYE_LIFT_M := 0.09
const DYE_CELL_M := 2.0
const DYE_RUN_S := 1.5
const LID_FALL_S := 0.9
const LID_HANG_RAD := 1.48
const THREAD_COLOUR := Color("f7e9c8")
const YARN_COLOURS := [Color("f0dfb8"), Color("c8553a"), Color("4b6f9c"), Color("dca24a")]

var _colour := Color.WHITE
var _height := Callable()
var _models := {}
var _running: Array[Callable] = []
var _yarn := {}
var _lids := {}
var _thread_box: BoxMesh


func setup(colour: Color, height: Callable) -> void:
	_colour = colour
	_height = height
	_thread_box = BoxMesh.new()
	var thread := StandardMaterial3D.new()
	thread.albedo_color = THREAD_COLOUR
	thread.emission_enabled = true
	thread.emission = THREAD_COLOUR
	thread.emission_energy_multiplier = FlashGuard.whiten(0.3)
	thread.roughness = 0.9
	_thread_box.material = thread


func step(delta: float) -> void:
	for i in range(_running.size() - 1, -1, -1):
		if not _running[i].call(delta):
			_running.remove_at(i)


# The whole and the broken picture of one piece, hung at the middle of its box.
func dress(kind: String, half_height: float, id: String) -> Dictionary:
	var look: Dictionary = LOOKS[kind]
	var whole := _model(String(look["model"]), half_height)
	var rest: Node3D
	if look.has("lies"):
		rest = _model(String(look["model"]), half_height)
		(rest.get_child(0).find_child(String(look["drops"]), true, false) as Node3D).hide()
	else:
		rest = _model(String(look["broken"]), half_height)
	if look.has("dyed"):
		for model: Node3D in [whole, rest]:
			_dye(model.find_child(String(look["dyed"]), true, false) as MeshInstance3D)
	_models[id] = {"kind": kind, "rest": rest}
	return {"visual": whole, "remains": rest}


func broke(id: String, group_id: String, index: int, ball: Vector3, going: Vector3) -> void:
	var look: Dictionary = LOOKS[_models[id]["kind"]]
	var rest: Node3D = _models[id]["rest"]
	if look.has("lies"):
		var side := signf(going.dot(rest.global_basis.z))
		side = side if side != 0.0 else 1.0
		var low: Node3D = rest.get_child(0)
		var foot := rest.to_global(low.position)
		_run(_topple.bind(low, side), TOPPLE_S)
		_snap(Transform3D(rest.global_basis, foot), clampf(ball.y - foot.y, 1.5, 7.0), side)
	if _yarn.has(group_id):
		_run(_wind_in.bind(_yarn[group_id], index), YARN_BACK_S)


func _run(play: Callable, seconds: float) -> void:
	var clock := [0.0]
	_running.append(func(delta: float) -> bool:
		clock[0] += delta
		play.call(minf(clock[0] / seconds, 1.0))
		return clock[0] < seconds)


func _model(file: String, half_height: float) -> Node3D:
	var pivot := Node3D.new()
	var low := (load(DIR + file + ".glb") as PackedScene).instantiate() as Node3D
	low.position.y = -half_height
	low.set_meta("half", half_height)
	pivot.add_child(low)
	Bodies.apply_surfaces(low, WORLD, false)
	for part: GeometryInstance3D in low.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = SEEN_M
		part.visibility_range_end_margin = 20.0
	return pivot


func _dye(pool: MeshInstance3D) -> void:
	if pool == null:
		return
	var wet := StandardMaterial3D.new()
	wet.albedo_color = _colour
	wet.roughness = 0.18
	wet.emission_enabled = true
	wet.emission = _colour
	wet.emission_energy_multiplier = 0.35
	pool.material_override = wet


func _topple(t: float, low: Node3D, side: float) -> void:
	var fall := t * t * (1.0 + 0.09 * sin(t * PI) * t)
	low.rotation.x = side * TOPPLE_RAD * minf(fall, 1.0)
	low.position.z = side * TOPPLE_SLIDE_M * t
	low.position.y = -float(low.get_meta("half")) - TOPPLE_SINK_M * t


# Every thread parts where the ball went through. Both ends whip back to the beams, swinging the way it went.
func _snap(at: Transform3D, cut: float, side: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _thread_box
	many.instance_count = THREADS * 2
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 12, 16))
	add_child(view)
	view.global_transform = at
	_whip(0.0, view, cut, side)
	_run(func(t: float) -> void:
		_whip(t, view, cut, side)
		if t >= 1.0:
			view.queue_free(), SNAP_S)


func _whip(t: float, view: MultiMeshInstance3D, cut: float, side: float) -> void:
	for i in THREADS:
		var x := (float(i) / (THREADS - 1) - 0.5) * THREAD_SPAN_M
		# The threads nearest the ball go first, and the outer ones a beat later.
		var late := absf(x) / THREAD_SPAN_M * 0.24
		var mine := clampf((t - late) / (1.0 - late), 0.0, 1.0)
		var left := lerpf(1.0, 0.16, 1.0 - pow(1.0 - mine, 3.0)) * (1.0 - smoothstep(0.75, 1.0, mine))
		var swing := side * (1.5 * sin(minf(mine * 2.6, PI)) + 0.35 * sin(mine * 17.0 + i) * (1.0 - mine))
		for up in 2:
			var root := Vector3(x, THREAD_HIGH_M if up == 1 else THREAD_LOW_M, 0.0)
			var length := maxf(absf(root.y - cut) * left, 0.001)
			var down := Vector3(0.12 * sin(i * 2.1) * mine, -cos(swing) if up == 1 else cos(swing), sin(swing)).normalized()
			var flat := down.cross(Vector3.FORWARD if absf(down.z) < 0.9 else Vector3.RIGHT).normalized()
			view.multimesh.set_instance_transform(i * 2 + up,
				Transform3D(Basis(flat * THREAD_M, down * length, down.cross(flat) * THREAD_M), root + down * length * 0.5))


# ---- yarn over the way, from every frame to the machine it feeds ----

func string_yarn(group_id: String, spots: Array[Vector3], to: Vector3) -> void:
	to.y = float(_height.call(to.x, to.z)) + YARN_TO_M
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	var cord := BoxMesh.new()
	var wool := StandardMaterial3D.new()
	wool.vertex_color_use_as_albedo = true
	wool.roughness = 0.95
	cord.material = wool
	many.mesh = cord
	many.instance_count = spots.size()
	var view := MultiMeshInstance3D.new()
	view.name = "Yarn_" + group_id
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_yarn[group_id] = {"many": many, "to": to, "from": spots.map(func(s: Vector3) -> Vector3: return s + Vector3.UP * YARN_FROM_M)}
	for i in spots.size():
		many.set_instance_color(i, YARN_COLOURS[i % YARN_COLOURS.size()])
		_wind_in(0.0, _yarn[group_id], i)


func _wind_in(t: float, yarn: Dictionary, index: int) -> void:
	var to: Vector3 = yarn["to"]
	var from: Vector3 = (yarn["from"][index] as Vector3).lerp(to, t * t)
	var way := to - from
	var length := way.length()
	if t >= 1.0 or length < 0.1:
		yarn["many"].set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), to))
		return
	var side := way.cross(Vector3.UP).normalized()
	yarn["many"].set_instance_transform(index, Transform3D(Basis(side * YARN_M, way.cross(side).normalized() * YARN_M, way), (from + to) * 0.5))


# ---- dye that runs over the deck ----

func stain(at: Vector3, yaw: float, length: float, width: float) -> void:
	var along := Vector3(sin(yaw), 0.0, cos(yaw))
	var across := Vector3(along.z, 0.0, -along.x)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide := int(ceilf(width / DYE_CELL_M))
	var long := int(ceilf(length / DYE_CELL_M))
	for j in long + 1:
		for i in wide + 1:
			var u := (float(i) / wide - 0.5) * width
			var v := float(j) / long * length
			var p := at + across * u + along * v
			p.y = float(_height.call(p.x, p.z)) + DYE_LIFT_M
			tool.set_uv(Vector2(u, v))
			tool.add_vertex(p)
	for j in long:
		for i in wide:
			var a := j * (wide + 1) + i
			for index in [a, a + 1, a + wide + 1, a + 1, a + wide + 2, a + wide + 1]:
				tool.add_index(index)
	tool.generate_normals()
	var wet := ShaderMaterial.new()
	wet.shader = DYE
	wet.set_shader_parameter("dye", _colour)
	wet.set_shader_parameter("size", Vector2(width, length))
	wet.set_shader_parameter("seed", fposmod(at.x * 0.37 + at.z * 0.71, 50.0))
	wet.set_shader_parameter("run", 0.0)
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = wet
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_run(func(t: float) -> void: wet.set_shader_parameter("run", 1.0 - pow(1.0 - t, 2.4)), DYE_RUN_S)


# ---- a lid that swings down ----

func lay_lid(floor_id: String, faces: PackedVector3Array, frame: Dictionary) -> void:
	var hinge2: Vector2 = frame["at"] + frame["along"] * float(frame["length"]) * 0.5
	var hinge := Vector3(hinge2.x, faces[0].y, hinge2.y)
	var ends := PackedFloat32Array()
	for p in faces:
		if (Vector2(p.x, p.z) - hinge2).dot(frame["along"]) > 0.0:
			ends.append(p.y)
	ends.sort()
	hinge.y = (ends[0] + ends[-1]) * 0.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in faces:
		tool.add_vertex(p - hinge + Vector3.UP * 0.05)
	tool.generate_normals()
	var net := ShaderMaterial.new()
	net.shader = NET
	net.set_shader_parameter("cord", Color("f6e6bd"))
	net.set_shader_parameter("carrier", Color("c8553a"))
	net.set_shader_parameter("cord_step", 1.5)
	net.set_shader_parameter("cord_width", 0.2)
	net.set_shader_parameter("carrier_step", 6.0)
	net.set_shader_parameter("carrier_width", 0.42)
	var view := MeshInstance3D.new()
	view.name = "Lid_" + floor_id
	view.mesh = tool.commit()
	view.material_override = net
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	view.global_position = hinge
	var axis := Vector3(frame["across"].x, 0.0, frame["across"].y)
	_lids[floor_id] = {"view": view, "axis": axis}


func drop_lid(floor_id: String) -> void:
	var view: Node3D = _lids[floor_id]["view"]
	var axis: Vector3 = _lids[floor_id]["axis"]
	_run(func(t: float) -> void:
		var swing := t * t if t < 0.6 else 1.0 - 0.64 * pow(1.0 - (t - 0.6) / 0.4, 2.0) + 0.05 * sin((t - 0.6) * 15.0) * (1.0 - t)
		view.basis = Basis(axis, -LID_HANG_RAD * swing), LID_FALL_S)
