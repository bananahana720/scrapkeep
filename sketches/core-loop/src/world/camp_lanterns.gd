extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_fair_layout.gd")
const Banks := preload("res://src/world/camp_banks.gd")
const Crossing := preload("res://src/world/camp_crossing.gd")
const HONEY := Color("ffad42")
const ICE := Color("52faff")
const PEACH := Color("ff7741")
const WIRE := Color("293044")

var _bulbs: Array[Vector3] = []
var _inks: Array[Color] = []
var _sizes: Array[float] = []


func build(parent: Node3D, hub) -> Array:
	var ridge := Layout.ridge()
	var track := ridge * Layout.TRACK
	var spring := ridge * Layout.SPRING
	var pen: Node3D = hub.piece("camp_pet_pen")
	var fire: Node3D = hub.piece("camp_fire_pit")
	var pools := [
		{"name": "Race", "at": track + ridge.basis * Vector3(2.7, 4.5, 2.3), "color": Color("ffbc74"), "energy": 11.0, "range": 10.0},
		{"name": "Flight", "at": spring + ridge.basis * Vector3(-2.5, 5.2, 2.8), "color": Color("85eeff"), "energy": 11.0, "range": 11.0},
		{"name": "Pool", "at": Layout.BATH + Vector3.UP * 3.9, "color": Color("80edff"), "energy": 6.6, "range": 8.7},
		{"name": "Picnic", "at": Layout.BROOD + Vector3.UP * 4.4, "color": Color("ffd492"), "energy": 8.0, "range": 11.0},
	]
	_begin()
	if pen != null and pen.has_node("BoneCanopy"):
		var roof := pen.transform * (pen.get_node("BoneCanopy") as Node3D).transform
		pools.append({"name": "Porch", "at": pen.transform * Vector3(-1.0, 4.7, 4.8), "color": Color("ffc37e"), "energy": 15.0, "range": 14.0})
		for side: float in [-1.0, 1.0]:
			_bulb(roof * Vector3(side * 2.99, 2.76, 1.28), HONEY, 0.36)
			var hook := _mast(roof * Vector3(side * 9.0, 0, 3.5), 5.45, side)
			_string(roof * Vector3(side * 3.34, 3.55, 1.63), hook, 5, 0.85, HONEY)
			_string(hook, _mast(roof * Vector3(side * 12.2, 0, -4.9), 6.2, -side), 6, 1.28, PEACH)
	if fire != null:
		pools.append({"name": "Supper", "at": fire.position + Vector3.UP * 3.5, "color": Color("ff973e"), "energy": 18.0, "range": 14.5})
		_bulb(fire.position + Vector3.UP * 0.87, PEACH, 0.58)
	var kitchen := _mast(Vector3(-2, 0, 6), 7.1, -1.0)
	_string(kitchen, _mast(Vector3(10, 0, -4), 7.35, 1.0), 10, 1.05, HONEY)
	_string(kitchen, _mast(Vector3(-9, 0, 16.1), 6.75, -1.0), 7, 1.3, PEACH)
	var post := _mast(spring + ridge.basis * Vector3(3.2, 0, -3.5), 5.66, 1.0)
	var end := _mast(spring + ridge.basis * Vector3(3.9, 0, 3.4), 4.69, -1.0)
	_string(post, end, 6, 0.86, ICE)
	for index in 18:
		var rim := track + Vector3.RIGHT.rotated(Vector3.UP, index * TAU / 18) * 3.68
		_bulb(rim + Vector3.UP * 0.09, HONEY, 0.105)
	for index in 12:
		var rim := Layout.BATH + Vector3.UP * 0.62 + Vector3.RIGHT.rotated(Vector3.UP, index * TAU / 12) * 1.98
		_bulb(rim, ICE, 0.12)
	_boardwalk(Layout.POST_ROAD)
	_boardwalk(Layout.YARD_ROAD)
	_post_road()
	_sewing_bench(ridge.translated_local(Crossing.KENNEL + Vector3(-0.48, -0.03, -1.64)).rotated_local(Vector3.UP, 0.26))
	_tea_table(Layout.TEA_TABLE)
	_fair_lights()
	var copper := _mount(parent, "CopperLines", _finish())
	copper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gardens := Banks.tea_gardens()
	for index in gardens.size():
		_begin()
		_tea_garden(gardens[index], index)
		var stall := _mount(parent, "TeaGarden" + str(index), _finish())
		stall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_begin()
	_start_line(ridge.translated_local(Layout.START_LINE).rotated_local(Vector3.RIGHT, 0.38))
	for index in _bulbs.size():
		var shade := _inks[index]
		_turned(_bulbs[index], Basis.IDENTITY.scaled(Vector3.ONE * _sizes[index]), [[-1.12, 0.47, shade],
			[-0.8, 0.86, shade], [0, 1, shade.lightened(0.82)], [0.88, 0.89, shade], [1.12, 0.46, shade]], 5 if _sizes[index] < 0.25 else 7)
	var paper := _mount(parent, "CellLanterns", _finish())
	(paper.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halos(parent)
	return pools


func _plank(pose: Transform3D, centre: Vector3, size: Vector3, ink: Color) -> void:
	var axes := pose.basis.scaled_local(Vector3(size.x * 0.707, size.y, size.z * 0.707)) * Basis(Vector3.UP, PI / 4)
	_turned(pose * centre, axes, [[-0.5, 0, LEATHER], [-0.5, 1, ink.darkened(0.37)],
		[0.39, 1, ink], [0.5, 0.96, ink.lightened(0.12)], [0.5, 0, ink]], 4)


func _bench(pose: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		_plank(pose, Vector3(1.25 * side, 0.45, 0), Vector3(0.3, 1.1, 0.97), LEATHER)
		_plank(pose, Vector3(0, 0.97, 0.32 * side), Vector3(3.63, 0.19, 0.62), Color("cf7641"))
		_oval(pose * Vector3(side * 1.26, 0.98, 0.63), Vector3.ONE * 0.077, BRASS)


func _tea_table(pose: Transform3D) -> void:
	_bench(pose)
	var kettle := pose * Layout.KETTLE
	var copper := Color("d14b22")
	_turned(kettle, pose.basis, [[0, 0.43, INK], [0.16, 0.57, BRASS], [0.38, 0.6, copper], [0.66, 0.46, copper],
		[0.71, 0.38, WIRE], [0.75, 0.44, BRASS], [0.86, 0.12, BRASS], [1, 0.1, INK], [1.02, 0, LEATHER]], 12)
	_turned(kettle + Vector3.UP * 0.51, pose.basis * Basis(Vector3.RIGHT, PI / 2), [[-0.07, 0.79, LEATHER],
		[0.07, 0.79, INK], [0.07, 0.68, BRASS], [-0.07, 0.68, LEATHER], [-0.07, 0.79, INK]], 14)
	_turned(kettle + Vector3.UP * 0.18, pose.basis * Layout.SPOUT, [[0.36, 0.24, LEATHER],
		[0.77, 0.11, copper], [1.14, 0.16, BRASS], [1.16, 0, INK]], 8)
	for index in 3:
		var cup := pose * Vector3(0.63 + 0.4 * index, 1.06, 0.24 if index % 2 else -0.17)
		_turned(cup, pose.basis, [[0, 0.16, INK], [0.32, 0.24, ENAMEL], [0.37, 0.24, CREAM], [0.37, 0.19, CREAM], [0.31, 0, LEATHER]], 8)
		_turned(pose * Vector3(1.92, 0.52 * index, -0.89), pose.basis, [[0, 0.47, LEATHER], [0.4, 0.54, copper],
			[0.5, 0.57, BRASS], [0.52, 0, LEATHER]], 9)
	_bulb(pose * Vector3(1.92, 1.82, -0.89), HONEY, 0.31)
	_bench(pose.translated_local(Vector3(-0.1, 0, 1.58)).scaled_local(Vector3(0.88, 0.48, 0.57)))


func _sewing_bench(pose: Transform3D) -> void:
	_bench(pose)
	for side: float in [-1.0, 1.0]:
		_plank(pose, Vector3(side * 1.56, 1.57, -0.41), Vector3(0.15, 3.4, 0.17), LEATHER)
		_bulb(pose * Vector3(side * 1.51, 2.62, -0.15), HONEY, 0.23)
	_plank(pose, Vector3(0, 3.04, -0.38), Vector3(3.95, 0.21, 0.19), Color("b8542f"))
	for index in 4:
		var ink: Color = [PEACH, ENAMEL, CREAM, Color("db4072")][index]
		var peg := pose * Vector3((index - 1.5) * 0.6, 3.08, -0.24)
		var fold := peg + pose.basis.z * 0.08 + Vector3.DOWN * (0.46 + 0.12 * (index % 2))
		var half := pose.basis.x * 0.28
		_panel(peg - half, peg + half, fold + half, fold - half, ink, ink.darkened(0.17))
		_panel(fold - half, fold + half, fold + Vector3.DOWN * 0.39, fold + Vector3.DOWN * 0.39, ink, ink.lightened(0.22))
		var spool := pose * Vector3((index - 1.5) * 0.79, 1.07, 0.06)
		_turned(spool, pose.basis, [[0, 0.33, LEATHER], [0.09, 0.33, BRASS], [0.1, 0.28, ink], [0.54, 0.28, ink],
			[0.55, 0.33, LEATHER], [0.62, 0.33, BRASS], [0.62, 0.09, CREAM], [0.58, 0, INK]], 9)
	var box := pose.translated_local(Vector3(-2.24, 0, 0.94)).rotated_local(Vector3.UP, 0.33)
	_plank(box, Vector3.UP * 0.32, Vector3(1.53, 0.64, 0.92), Color("bc3732"))
	_plank(box, Vector3.UP * 0.66, Vector3(1.59, 0.13, 0.98), BRASS)
	for side: float in [-1.0, 1.0]:
		var axis := box.basis * Basis(Vector3.BACK, -side * 0.27)
		var grip := box * Vector3(side * 0.32, 0.7, 0)
		_turned(grip, axis, [[0, 0.09, INK], [0.34, 0.13, ENAMEL], [0.46, 0.07, BRASS], [0.97, 0.07, CREAM]], 6)
		_turned(grip + axis.y * 0.94, axis * Basis(Vector3.BACK, PI / 2), [[-0.22, 0.16, INK], [0.24, 0.15, CREAM], [0.26, 0, INK]], 6)


func _tea_garden(pose: Transform3D, index: int) -> void:
	var cloth: Color = [Color("dc5225"), ENAMEL, Color("ac4678")][index % 3]
	var peak := pose * Vector3(0, 5.27 + 0.47 * (index % 3), -0.53)
	for side: float in [-1.0, 1.0]:
		for depth: float in [-2.21, 1.11]:
			var post := pose * Vector3(side * 3.1, 0, depth)
			_turned(post, pose.basis, [[-0.69, 0.25, INK], [0.42, 0.21, BRASS], [3.65, 0.13, LEATHER], [3.93, 0, BRASS]], 7)
		_bulb(pose * Vector3(side * 2.62, 2.52, 1.21), HONEY, 0.44)
		var corner := pose * Vector3(side * 3.69, 3.61, -2.42)
		_panel(corner, corner + pose.basis.z * 3.75, peak, peak, cloth.darkened(0.32), cloth)
	for stripe in 9:
		var start := pose * Vector3(stripe * 0.82 - 3.69, 3.61, -2.42)
		var end := start + pose.basis.x * 0.82
		var reach := pose.basis.z * 3.75
		var ink := CREAM if stripe in [1, 7] else cloth
		_panel(start, end, peak, peak, ink, ink.lightened(0.37))
		_panel(start + reach, end + reach, peak, peak, ink.darkened(0.16), ink.lightened(0.28))
		var edge := start.lerp(end, 0.5) + reach + Vector3.DOWN * 0.52
		_panel(start + reach, end + reach, edge, edge, ink, ink.darkened(0.17))
	_string(pose * Vector3(-3.1, 3.62, 1.09), pose * Vector3(3.1, 3.62, 1.09), 5, 0.56, HONEY)
	for pot in 4:
		var base := pose * Vector3(pot * 1.55 - 2.27, 0, 1.63)
		_turned(base, pose.basis, [[-0.15, 0.52, LEATHER], [0.74, 0.7, cloth], [0.87, 0.76, BRASS], [0.9, 0, LEATHER]], 8)
		for leaf in 7:
			var reach := Vector3.FORWARD.rotated(Vector3.UP, leaf * 2.4 + pot) * (0.94 - leaf * 0.11)
			_leaf(base + Vector3.UP * 0.84, reach, 0.43 + leaf * 0.154, 0.26, LEAVES[leaf % 4])


func _boardwalk(road: Array) -> void:
	var last: Vector3 = road[0] + Vector3.UP * 0.03
	var across: Vector3 = road[0].direction_to(road[1]).cross(Vector3.UP)
	for span in range(0, road.size() - 1, 3):
		var start: Vector3 = road[span]
		var boards := ceili(start.distance_to(road[span + 3]) / 0.72)
		for index in range(1, boards + 1):
			var next := start.bezier_interpolate(road[span + 1], road[span + 2], road[span + 3], float(index) / boards) + Vector3.UP * 0.03
			var edge := last.direction_to(next).cross(Vector3.UP)
			var ink := Color("da9359").darkened(0.12 + 0.11 * sin(index * 5.93 + span))
			var width := 2.2 + 0.11 * cos(index * 3.6)
			var front := next.lerp(last, 0.055)
			_panel(last - across * width, front - edge * width, front + edge * width, last + across * width, ink, ink.lightened(0.16))
			for side: float in [-1.0, 1.0]:
				var stripe := CREAM if index % 4 < 2 else ENAMEL
				_panel(last + across * width * side, next + edge * width * side, next + edge * 2.42 * side, last + across * 2.42 * side, stripe, stripe)
				if index % 5 == 2:
					_bulb(next + edge * 2.49 * side + Vector3.UP * 0.15, HONEY, 0.21)
			last = next
			across = edge


func _post_road() -> void:
	var quay := Layout.POST + Vector3.BACK * 4.15
	var mast := _mast(quay, 6.42, -1.0)
	_string(mast, _mast(Vector3(49, 0, -9.4), 4.8, 1.0), 8, 1.3, PEACH)
	_string(mast, _mast(Vector3(77, 0, 3.9), 5.5, 1.0), 8, 1.55, HONEY)
	for index in 6:
		var bag := quay + Vector3(1.3 + index % 3 * 1.46, 0, floorf(index / 3.0) * 1.44)
		var height := 1.63 + sin(index * 7.0) * 0.5
		_turned(bag, Basis.IDENTITY, [[-0.1, 0.51, LEATHER], [0.5, 0.87, BRASS], [height * 0.7, 0.71, CREAM],
			[height, 0.16, LEATHER], [height + 0.1, 0.15, ENAMEL], [height + 0.31, 0.32, BRASS], [height + 0.33, 0, LEATHER]], 8)
	for bed: Vector3 in [Vector3(54, 0, 3), Vector3(49, 0, -10.2), Vector3(62, 0, 4), Vector3(76, 0, 5), Vector3(87, 0, -3)]:
		for blade in 14:
			var reach := Vector3.BACK.rotated(Vector3.UP, blade * 2.4 + bed.x) * (3.6 - blade * 0.23)
			_leaf(bed, reach, 1.5 + blade * 0.33, 0.67, LEAVES[blade % 4])
			if blade > 10:
				_bulb(bed + reach + Vector3.UP * (1.5 + blade * 0.33) * 0.73, PEACH, 0.19)


func _fair_lights() -> void:
	var skee := Layout.station_pose("skee")
	var lockers := Layout.station_pose("lockers")
	var radio := Layout.station_pose("settings")
	var stall := Layout.station_pose("moss")
	var wall := Layout.station_pose("achieve")
	var deck := Layout.place(Layout.BARGE_AT, deg_to_rad(Layout.BARGE_YAW_DEG))
	for side: float in [-1.0, 1.0]:
		for index in 13:
			var distance := index * 1.88
			var lip := smoothstep(20.0, 25.4, distance)
			var height := 1.56 + minf(distance, 20.0) * 0.06 + lip * 1.82
			_bulb(skee * Vector3(side * 2.95, height, -distance), HONEY if index % 3 else ICE, 0.17)
		_string(lockers * Vector3(0, 6.4, 2.76), lockers * Vector3(side * 10, 5.9, 4.48), 9, 0.91, ICE)
		_string(stall * Vector3(side * 5.7, 5.58, 1.53), _mast(stall * Vector3(side * 9, 0, 5), 4.4, side), 5, 0.82, HONEY)
		_string(wall * Vector3(side * 6.4, 6.1, 0.6), wall * Vector3(0, 7.22, 0.6), 5, 0.46, HONEY)
		_string(deck * Vector3(0, 17.6, 0), deck * Vector3(side * 22.6, 4.7, 0), 10, 2.2, PEACH)
		for index in 5:
			_bulb(deck * Vector3(side * (index * 6 + 3), 1.65, 22.56), ICE, 0.65)
			_bulb(deck * Vector3(side * 32.56, 1.65, (index - 2) * 7.5), PEACH, 0.65)
	_string(_mast(radio * Vector3(-4.4, 0, -1.82), 6.25, 1.0), _mast(radio * Vector3(5.6, 0, -1.82), 4.58, -1.0), 9, 1.02, PEACH)
	var yard := Layout.SANDBOX_AT + Vector3.RIGHT * 21.5
	_string(_mast(yard + Vector3.FORWARD * 5, 6.5, 1.0), _mast(yard + Vector3.BACK * 5, 6.5, 1.0), 9, 1.22, ICE)
	for index in 8:
		var angle := TAU * (index + 0.5) / 8
		var foot := Layout.SANDBOX_AT + Vector3.RIGHT.rotated(Vector3.UP, angle) * 23.4
		for leaf in 8:
			var reach := Vector3.RIGHT.rotated(Vector3.UP, leaf * 2.4) * 2.8
			_leaf(foot, reach, 1.55 + leaf * 0.42, 0.76, LEAVES[leaf % 4])
		_bulb(foot + Vector3.UP * 3.4, ICE, 0.49)


func _start_line(slope: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		var ink := HONEY if side < 0.0 else ICE
		for column in 8:
			var check := slope * Vector3(side * column * 0.37, 0.052, -0.37 if column % 2 else 0.0)
			var across := slope.basis.x * side * 0.36
			var along := slope.basis.z * 0.36
			_panel(check, check + across, check + across + along, check + along, ink, CREAM)
		var edge := slope * Vector3(side * 3.1, 0.08, 0)
		for index in 3:
			_bulb(edge + slope.basis.z * (index - 1) * 0.32, ink, 0.13)


func _mast(foot: Vector3, height: float, lean: float) -> Vector3:
	var axes := Basis(Vector3.BACK, lean * 0.12)
	_turned(foot, axes, [[-0.22, 0.26, WIRE], [0.67, 0.24, LEATHER], [0.75, 0.24, BRASS], [0.91, 0.15, ENAMEL],
		[height - 0.32, 0.089, WIRE], [height - 0.28, 0.16, BRASS], [height, 0.13, ENAMEL], [height + 0.08, 0, BRASS]], 8)
	var hook := foot + axes.y * height
	_bulb(hook + Vector3.UP * 0.28, HONEY, 0.24)
	return hook


func _string(start: Vector3, end: Vector3, count: int, dip: float, ink: Color) -> void:
	var last := start
	for index in range(1, count + 2):
		var blend := float(index) / (count + 1)
		var hook := start.lerp(end, blend) + Vector3.DOWN * (4.0 * dip * blend * (1.0 - blend))
		var wire := Vector3.UP * 0.054
		_panel(last, hook, hook + wire, last + wire, WIRE, LEATHER)
		last = hook
		if index > count:
			break
		var size := 0.16 if index % 2 == 0 else 0.24
		var socket := hook - Vector3.UP * (size * 1.37)
		_turned(socket, Basis.IDENTITY.scaled(Vector3.ONE * size), [[-1.35, 0, WIRE], [-1.23, 0.58, BRASS],
			[-1.08, 0.58, WIRE], [1.05, 0.52, WIRE], [1.21, 0.5, BRASS], [1.5, 0.1, LEATHER]], 6)
		_bulb(socket, ink if index % 2 else ink.lightened(0.47), size)


func _bulb(at: Vector3, ink: Color, size: float) -> void:
	_bulbs.append(at)
	_inks.append(ink)
	_sizes.append(size)


func _halos(parent: Node3D) -> void:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.04), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0, 0.24, 0.65, 1])
	var glow := GradientTexture2D.new()
	glow.gradient = fade
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(0.5, 0)
	glow.width = 64
	glow.height = 64
	var bloom := paint()
	bloom.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bloom.billboard_keep_scale = true
	bloom.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bloom.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bloom.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bloom.albedo_texture = glow
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = _bulbs.size()
	for index in _bulbs.size():
		batch.set_instance_color(index, _inks[index])
		batch.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _sizes[index] * 10.5), _bulbs[index]))
	var glow_view := MultiMeshInstance3D.new()
	glow_view.name = "LampHalos"
	glow_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_view.multimesh = batch
	glow_view.material_override = bloom
	parent.add_child(glow_view)
	var apron := bloom.duplicate() as StandardMaterial3D
	apron.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	var spots := [
		[Layout.station_pose("settings") * Vector3(0, 0, 2), PEACH],
		[Layout.station_pose("lockers") * Vector3(-5, 0, 2), ICE],
		[Layout.station_pose("lockers") * Vector3(5, 0, 2), ICE],
		[Layout.station_pose("achieve") * Vector3(0, 0, 2), HONEY],
		[Layout.station_pose("moss") * Vector3(0, 0, 3), HONEY],
		[Layout.SANDBOX_AT + Vector3.RIGHT * 21, ICE],
		[Layout.TRIAL_AT + Vector3(-24, 0, 8), PEACH],
	]
	var pools := MultiMesh.new()
	pools.transform_format = MultiMesh.TRANSFORM_3D
	pools.use_colors = true
	pools.mesh = QuadMesh.new()
	pools.instance_count = spots.size()
	for index in spots.size():
		var axes := Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * 14.0)
		pools.set_instance_color(index, Color(spots[index][1], 0.59))
		pools.set_instance_transform(index, Transform3D(axes, spots[index][0] + Vector3.UP * 0.085))
	var wash := MultiMeshInstance3D.new()
	wash.name = "StallGlow"
	wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wash.multimesh = pools
	wash.material_override = apron
	parent.add_child(wash)
