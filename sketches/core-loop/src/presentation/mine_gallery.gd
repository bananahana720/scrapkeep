extends Node3D

const DigFx := preload("res://src/presentation/dig_fx.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const RimCut := preload("res://src/presentation/rim_cut.gd")
const Palette := preload("res://src/core/palette.gd")
const Stone := preload("res://src/presentation/rim_vault.gdshader")
const Metal := preload("res://src/presentation/rim_pump.gdshader")
const Beam := preload("res://src/presentation/rim_sun.gdshader")
const Dust := preload("res://src/presentation/rim_haze.gdshader")
const HINGE := Vector3(0, -1.29, 0)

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
var _is_sinkhole := false


# All three exports use the park's axes. The smaller tiered arenas have their own frame.
static func hang(fx: DigFx, plan: Dictionary, frame := Transform3D.IDENTITY) -> void:
	var gallery := new()
	gallery.name = "MineGallery"
	gallery.transform = frame
	for section in ["vault", "lodes", "haulage"]:
		var path := "res://assets/models/dig/%s_%s.glb" % [plan.model, section]
		var piece := load(path) as PackedScene
		if piece == null:
			gallery.free()
			return
		gallery.add_child(piece.instantiate())
	fx.add_child(gallery)
	gallery._dress(plan)
	gallery._rake(plan.dust, fx.lamp_centres)
	gallery._move(0.0)
	fx.drive_advanced.connect(gallery._move)


func _dress(plan: Dictionary) -> void:
	_is_sinkhole = String(plan.model) == "sinkhole"
	var stone := ShaderMaterial.new()
	stone.shader = Stone
	stone.set_shader_parameter("stone", load("res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png"))
	stone.set_shader_parameter("sinkhole_mode", 1.0 if _is_sinkhole else 0.0)
	var steel := ShaderMaterial.new()
	steel.shader = Metal
	steel.set_shader_parameter("iron", load("res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png"))
	steel.set_shader_parameter("sinkhole_mode", 1.0 if _is_sinkhole else 0.0)
	for view: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		# The ceiling and pendants span the park. Their light is baked into
		# the rock rather than redrawing the entire vault in every shadow split.
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match view.name:
			&"BrokenArch", &"PendantStone":
				view.material_override = stone
			&"GantryRail", &"WindingBridge":
				# Both batches span the mine, including the outer shuttles.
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
	_rail = RimCut.rail_loop(find_children("ChainPin_*", "Node3D", true, false))
	_speed = plan.speed
	_loop_cars = plan.cars
	for start: Node3D in find_children("Spur0_*", "Node3D", true, false):
		var stop := start.get_parent().get_node(String(start.name).replace("Spur0_", "Spur1_")) as Node3D
		_spurs.append(Spur.new(start.position, stop.position))
	for i in 2:
		var low := find_child("HoistLow_%d" % i, true, false) as Node3D
		var high := find_child("HoistHigh_%d" % i, true, false) as Node3D
		_bottom.append(low.position)
		_top.append(high.position)
	for batch in [_trolleys, _cars, _cages]:
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = _bottom.size() if batch == _cages else _loop_cars + _spurs.size()
	_view("Wheelsets", _trolleys, steel)
	_view("Carriers", _cars, steel)
	_view("Cages", _cages, steel)


func _view(label: String, batch: MultiMesh, finish: Material) -> void:
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = finish
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	if batch == _cages:
		GraphicsPreset.register_scenery(view)


func _move(seconds: float) -> void:
	var loop := _rail.get_baked_length()
	for i in _cars.instance_count:
		var trolley: Transform3D
		if i < _loop_cars:
			var travel := fposmod(seconds * _speed + i * loop / _loop_cars, loop)
			trolley = _rail.sample_baked_with_rotation(travel, true)
		else:
			var spur := i - _loop_cars
			trolley = _spurs[spur].carriage(seconds * _speed + spur * 127.0)
		var forward := -trolley.basis.z
		trolley.basis = Basis.looking_at(forward, Vector3.UP)
		_trolleys.set_instance_transform(i, trolley)
		# The wheels follow the incline. Gravity keeps each bin plumb under its pivot.
		var plumb := Basis.looking_at(forward * Vector3(1, 0, 1), Vector3.UP)
		var bin := Transform3D(plumb, trolley * HINGE - plumb * HINGE)
		_cars.set_instance_transform(i, bin)
		_spill.move_pool(i, bin.origin + Vector3.DOWN * 7.5)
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


func _rake(density: float, lamps: Array[Vector3]) -> void:
	var warm := find_children("Gantry_*", "Node3D", true, false)
	var vents := find_children("Rift_*", "Node3D", true, false)
	var size := transform.basis.x.length()
	var pools := RimCut.LightPools.new()
	pools.name = "GantryLight"
	for socket: Node3D in warm:
		pools.add_pool(_spill_position(socket), Palette.SODIUM, 19.5 * size * size, 54.0)
	for socket: Node3D in find_children("OreLode_*", "Node3D", true, false):
		pools.add_pool(_spill_position(socket), Color("d88438") if _is_sinkhole else Color("4ccfff"), 17.0 * size * size, 56.0)
	for vent: Node3D in vents:
		pools.add_pool(vent.position + Vector3.UP * 31.0, Color("f2e4c4") if _is_sinkhole else Color("6dcfff"), 18.0 * size * size, 66.0)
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
		_spill.add_pool(Vector3.ZERO, Color("e8a654") if _is_sinkhole else Color("61ceff"), 27.0 * size * size, 61.0)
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
		dust.set_instance_transform(i, Transform3D(axes, aperture.position - down * 96.0))
		dust.set_instance_custom_data(i, Color.BLACK)
	for i in warm.size():
		var lamp: Node3D = warm[i]
		# Tilt the lamp spill across the line and let the hanging dust open out below the hood.
		var down := Vector3(sin(lamp.position.x) * .22, -1, cos(lamp.position.z) * .27).normalized()
		var axes := Basis(Quaternion(Vector3.DOWN, down)).scaled_local(Vector3(12, 27, 9))
		dust.set_instance_transform(vents.size() + i, Transform3D(axes, lamp.position + down * 27.0))
		dust.set_instance_custom_data(vents.size() + i, Color.WHITE)
	_view("LightShafts", dust, light)

	var mist := ShaderMaterial.new()
	mist.shader = Dust
	mist.render_priority = -17
	mist.set_shader_parameter("extinction", density)
	mist.set_shader_parameter("opacity_limit", .78)
	var haze := MeshInstance3D.new()
	haze.name = "ColdAir"
	haze.mesh = volume
	haze.material_override = mist
	haze.position.y = -36.0
	haze.scale = Vector3(1080, 221, 1140)
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(haze)
