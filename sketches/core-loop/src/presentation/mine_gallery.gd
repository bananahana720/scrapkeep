extends Node3D

const DigFx := preload("res://src/presentation/dig_fx.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const SteelRope := preload("res://src/world/steel_rope.gd")
const RimCut := preload("res://src/presentation/rim_cut.gd")
const Palette := preload("res://src/core/palette.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const Stone := preload("res://src/presentation/rim_vault.gdshader")
const Metal := preload("res://src/presentation/rim_pump.gdshader")
const Beam := preload("res://src/presentation/rim_sun.gdshader")
const Dust := preload("res://src/presentation/rim_haze.gdshader")
const HINGE := Vector3(0, -1.29, 0)
# The line has stopped, as it does under reduced motion, when it has not moved for this long.
const RUMBLE_S := 0.25

class Spur:
	var middle: Transform3D
	var half_run: Vector3

	func _init(a: Vector3, b: Vector3) -> void:
		half_run = (b - a) * .5
		middle = Transform3D(Basis.looking_at(half_run, Vector3.UP), a.lerp(b, .5))

	func carriage(distance: float) -> Transform3D:
		# Ease into both loading stops at the same peak speed as the main line.
		return middle.translated(half_run * cos(distance / half_run.length()))


var _rail: Curve3D
var _loop_cars: int
var _spurs: Array[Spur] = []
var _trolleys := MultiMesh.new()
var _cars := MultiMesh.new()
var _cages := MultiMesh.new()
var _bottom := PackedVector3Array()
var _top := PackedVector3Array()
var _spill := RimCut.LightPools.new()
var _speed := 0.0
var _lift := 0.0
var _ground := Callable()
var _roofed := false
# From where to where along the rail, in metres, carts are drawn. Empty: everywhere.
var _in_sight: Array = []
var _rumble: Node3D
var _still_s := 0.0

# The gallery's own roof and all that hangs from it or shines through it. In a place with a rock roof of its own it would
# close every opening of that roof from above, or hang there from nothing.
const OF_THE_ARCH := ["BrokenArch", "PendantStone", "RailHangers", "RailBeyond", "WindingBridge", "HoistCage", "HoistLow_*", "HoistHigh_*",
	"Gantry_Stop*", "Spur?_*", "Gantry_Spur*", "OreLode_Spur*", "Rift_*"]

# From where to where along the rail, in metres, anybody under such a roof sees it. RailBeyond is the rest.
const IN_SIGHT_M := {"sinkhole": [Vector2(63, 506), Vector2(959, 1412), Vector2(1523, 1679)]}

# The lamp cradles built into GantryRail are as wide as a hut and hang from the rock on one thin pole. A rope at each corner
# carries them: which lamps, the corner across and along the cradle, its top over the lamp, and how far up is well inside the rock.
const CRADLES := {"sinkhole": ["Gantry_Lift02", "Gantry_Lift03", "Gantry_Lift05", "Gantry_Lift06"]}
const CRADLE_CORNER := Vector2(4.1, 1.1)
const CRADLE_TOP_M := 12.9
const CRADLE_ROPE_M := 29.0
const CRADLE_ROPE_THICK := 2.0


# All three exports use the park's axes. The smaller tiered arenas have their own frame. `roofed` says that the place has a
# rock roof of its own: then the gallery brings only its ore rail and its lamps, see OF_THE_ARCH.
static func hang(fx: DigFx, plan: Dictionary, frame := Transform3D.IDENTITY, ground := Callable(), roofed := false) -> void:
	for step: Callable in hang_steps(new(), fx, plan, frame, ground, roofed):
		step.call()


static func files(plan: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for section in ["vault", "lodes", "haulage"]:
		out.append("res://assets/models/dig/%s_%s.glb" % [plan.model, section])
	return out


# The same in pieces, for a caller that may not hold the frame: each section, then all that needs the whole of them.
# `gallery` is new and stays out of the tree until the last step, so a caller that stops early frees it.
static func hang_steps(gallery: Node3D, fx: DigFx, plan: Dictionary, frame: Transform3D, ground: Callable,
		roofed: bool) -> Array[Callable]:
	gallery.name = "MineGallery"
	gallery.transform = frame
	gallery._lift = float(plan.get("lift_m", 0.0)) if frame == Transform3D.IDENTITY else 0.0
	gallery._ground = ground
	gallery._roofed = roofed
	var steps: Array[Callable] = []
	var whole := [true]
	for path in files(plan):
		steps.append(func() -> void:
			var piece := load(path) as PackedScene
			if piece == null:
				whole[0] = false
			elif whole[0]:
				gallery.add_child(piece.instantiate()))
	steps.append(func() -> void:
		if not whole[0]:
			gallery.free()
			return
		fx.add_child(gallery)
		gallery._rumble = Anchor.make("ore_trolley")
		gallery.add_child(gallery._rumble)
		gallery._dress(plan)
		gallery._rake(plan, fx.lamp_centres)
		gallery._move(0.0)
		fx.drive_advanced.connect(gallery._move))
	return steps


func _dress(plan: Dictionary) -> void:
	if _roofed:
		for label: String in OF_THE_ARCH:
			for part in find_children(label, "Node3D", true, false):
				part.free()
	var stone := ShaderMaterial.new()
	stone.shader = Stone
	stone.set_shader_parameter("stone", load("res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png"))
	stone.set_shader_parameter("dry_rock", plan.dry_rock)
	var steel := ShaderMaterial.new()
	steel.shader = Metal
	steel.set_shader_parameter("iron", load("res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png"))
	steel.set_shader_parameter("dry_rock", plan.dry_rock)
	for view: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		# The ceiling and pendants span the park. Their light is baked into
		# the rock rather than redrawing the entire vault in every shadow split.
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match view.name:
			&"BrokenArch", &"PendantStone":
				view.position.y += _lift
				view.material_override = stone
			&"GantryRail", &"RailHangers", &"RailBeyond", &"WindingBridge":
				# Both batches span the mine, including the outer shuttles.
				view.position.y += _lift
				view.material_override = steel
			&"CarrierWheels":
				_trolleys.mesh = view.mesh
				view.free()
			&"SuspendedSkip":
				_cars.mesh = view.mesh
				view.free()
			&"HoistCage":
				_cages.mesh = view.mesh
				view.free()
	var pins := find_children("ChainPin_*", "Node3D", true, false)
	_rail = RimCut.rail_loop(pins, _lift)
	_speed = plan.speed
	_loop_cars = plan.cars
	if _roofed:
		_in_sight = IN_SIGHT_M.get(plan.model, [])
	for start: Node3D in find_children("Spur0_*", "Node3D", true, false):
		var stop := start.get_parent().get_node(String(start.name).replace("Spur0_", "Spur1_")) as Node3D
		_spurs.append(Spur.new(start.position + Vector3.UP * _lift, stop.position + Vector3.UP * _lift))
	for low: Node3D in find_children("HoistLow_*", "Node3D", true, false):
		_bottom.append(low.position)
		_top.append((find_child(String(low.name).replace("Low", "High"), true, false) as Node3D).position)
	for batch in [_trolleys, _cars, _cages]:
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = _bottom.size() if batch == _cages else _loop_cars + _spurs.size()
	_view("Wheelsets", _trolleys, steel)
	_view("Carriers", _cars, steel)
	if not _bottom.is_empty():
		_view("Cages", _cages, steel)
	if _roofed:
		_rope_cradles(CRADLES.get(plan.model, []))


func _rope_cradles(lamps: Array) -> void:
	if lamps.is_empty():
		return
	var rope := SteelRope.build(Vector3.ZERO, Vector3.UP * CRADLE_ROPE_M, 0.0)
	var ropes := MultiMesh.new()
	ropes.transform_format = MultiMesh.TRANSFORM_3D
	ropes.mesh = rope.mesh
	ropes.instance_count = lamps.size() * 4
	for i in ropes.instance_count:
		var lamp := find_child(lamps[i / 4], true, false) as Node3D
		var corner := CRADLE_CORNER * Vector2(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0)
		ropes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(CRADLE_ROPE_THICK, 1.0, CRADLE_ROPE_THICK)),
			lamp.position + Vector3(corner.x, CRADLE_TOP_M + _lift, corner.y)))
	# Nothing rides on these, so no bright line is worn into them.
	var plain := rope.material_override as ShaderMaterial
	plain.set_shader_parameter("wear", Color(0.3, 0.31, 0.32))
	_view("CradleRopes", ropes, plain)
	rope.free()


func _view(label: String, batch: MultiMesh, finish: Material) -> void:
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = finish
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	if batch == _cages:
		GraphicsPreset.register_scenery(view)


func _process(delta: float) -> void:
	_still_s += delta
	_rumble.visible = _still_s < RUMBLE_S


func _move(seconds: float) -> void:
	_still_s = 0.0
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	var ear := to_local(lens.global_position) if lens != null else Vector3.ZERO
	var nearest := INF
	var loop := _rail.get_baked_length()
	var drawn := 0
	for i in _cars.instance_count:
		var trolley: Transform3D
		if i < _loop_cars:
			var travel := fposmod(seconds * _speed + i * loop / _loop_cars, loop)
			if not _in_sight.is_empty() and not _in_sight.any(func(part: Vector2) -> bool: return travel > part.x and travel < part.y):
				continue
			trolley = _rail.sample_baked_with_rotation(travel, true)
		else:
			var spur := i - _loop_cars
			trolley = _spurs[spur].carriage(seconds * _speed + spur * 127.0)
		var forward := -trolley.basis.z
		trolley.basis = Basis.looking_at(forward, Vector3.UP)
		_trolleys.set_instance_transform(drawn, trolley)
		# The wheels follow the incline. Gravity keeps each bin plumb under its pivot.
		var plumb := Basis.looking_at(forward * Vector3(1, 0, 1), Vector3.UP)
		var bin := Transform3D(plumb, trolley * HINGE - plumb * HINGE)
		_cars.set_instance_transform(drawn, bin)
		_spill.move_pool(drawn, bin.origin + Vector3.DOWN * 7.5)
		var far := trolley.origin.distance_squared_to(ear)
		if far < nearest:
			nearest = far
			_rumble.position = trolley.origin
		drawn += 1
	if not _in_sight.is_empty():
		for batch: MultiMesh in [_trolleys, _cars, _spill.multimesh]:
			batch.visible_instance_count = drawn
	# Paired cages counterbalance each other and slow into their stops.
	var lift := .5 - .5 * cos(seconds * .22)
	for i in _cages.instance_count:
		var at := _bottom[i].lerp(_top[i], lift if i == 0 else 1.0 - lift)
		_cages.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		_spill.move_pool(_cars.instance_count + i, at + Vector3.DOWN * 7.8)


static func _spill_position(socket: Node3D) -> Vector3:
	# Long throws have a separate pool on the landing. The lamp still casts
	# its dust shaft from the actual housing, high above the rolling line.
	var bounce := socket.find_child("Bounce_*", false, false) as Node3D
	return socket.position if bounce == null else socket.transform * bounce.position


func _pool_origin(socket: Node3D) -> Vector3:
	if _lift > 0.0 and (String(socket.name).begins_with("Gantry_Spur") or String(socket.name).begins_with("OreLode_Spur")):
		if _ground.is_valid():
			var floor_y := float(_ground.call(Vector2(socket.position.x, socket.position.z)))
			return Vector3(socket.position.x, floor_y + 18.0, socket.position.z)
		return socket.position + Vector3.UP * _lift
	return _spill_position(socket)


func _rake(plan: Dictionary, lamps: Array[Vector3]) -> void:
	var warm := find_children("Gantry_*", "Node3D", true, false)
	var vents := find_children("Rift_*", "Node3D", true, false)
	var size := transform.basis.x.length()
	var pools := RimCut.LightPools.new()
	pools.name = "GantryLight"
	for socket: Node3D in warm:
		pools.add_pool(_pool_origin(socket), Palette.SODIUM, 19.5 * size * size, 54.0)
	for socket: Node3D in find_children("OreLode_*", "Node3D", true, false):
		pools.add_pool(_pool_origin(socket), plan.lode, 17.0 * size * size, 56.0)
	for vent: Node3D in vents:
		pools.add_pool(vent.position + Vector3.UP * (31.0 + _lift), plan.vent, 18.0 * size * size, 66.0)
	var local := transform.affine_inverse()
	# Consecutive lamp hoods on one wall share a single patch of light.
	var cursor := 0
	while cursor < lamps.size():
		var begin := cursor
		cursor += 1
		while cursor < lamps.size() and lamps[begin].distance_squared_to(lamps[cursor]) < 81.0:
			cursor += 1
		var mid := (lamps[begin] + lamps[cursor - 1]) * .5
		pools.add_pool(local * mid, Palette.SODIUM, 3.8, 21.0 / size)
	var bulb := RimCut.spill_mesh(13.0)
	pools.build(bulb)
	# The shader fades each source by distance. The batch itself spans the whole mine.
	pools.visibility_range_end = 0.0
	add_child(pools)
	_spill.name = "BucketLight"
	for i in _cars.instance_count:
		_spill.add_pool(Vector3.ZERO, Palette.SODIUM, 15.5 * size * size, 47.0)
	for i in _cages.instance_count:
		_spill.add_pool(Vector3.ZERO, plan.cage, 27.0 * size * size, 61.0)
	_spill.build(bulb)
	_spill.visibility_range_end = 0.0
	add_child(_spill)

	var volume := BoxMesh.new()
	volume.size = Vector3.ONE * 2.0
	var light := ShaderMaterial.new()
	light.shader = Beam
	light.set_shader_parameter("clearance", 7.0)
	var dust := MultiMesh.new()
	dust.transform_format = MultiMesh.TRANSFORM_3D
	dust.use_custom_data = true
	dust.mesh = volume
	dust.instance_count = vents.size() + warm.size()
	for i in vents.size():
		var aperture: Node3D = vents[i]
		var down := Vector3(.14, -1, -.12).normalized()
		var axes := Basis(Quaternion(Vector3.DOWN, down)).scaled_local(Vector3(37, 157, 26))
		dust.set_instance_transform(i, Transform3D(axes, aperture.position + Vector3.UP * _lift - down * 96.0))
		dust.set_instance_custom_data(i, Color.BLACK)
	for i in warm.size():
		var lamp: Node3D = warm[i]
		# Tilt the lamp spill across the line and let the hanging dust open out below the hood.
		var down := Vector3(sin(lamp.position.x) * .22, -1, cos(lamp.position.z) * .27).normalized()
		var axes := Basis(Quaternion(Vector3.DOWN, down)).scaled_local(Vector3(12, 27, 9))
		var base := lamp.position + (Vector3.UP * _lift if String(lamp.name).begins_with("Gantry_Spur") else Vector3.ZERO)
		dust.set_instance_transform(vents.size() + i, Transform3D(axes, base + down * 27.0))
		dust.set_instance_custom_data(vents.size() + i, Color.WHITE)
	_view("LightShafts", dust, light)

	var mist := ShaderMaterial.new()
	mist.shader = Dust
	mist.render_priority = -17
	mist.set_shader_parameter("extinction", plan.dust)
	mist.set_shader_parameter("opacity_limit", .78)
	var haze := MeshInstance3D.new()
	haze.name = "ColdAir"
	haze.mesh = volume
	haze.material_override = mist
	haze.position.y = -36.0
	haze.scale = Vector3(1080, 221, 1140)
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(haze)
