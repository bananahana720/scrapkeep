extends RefCounted

# Builds what stands in Camp. Each place is one node with its front along its own +Z, seated on
# the ground, and names the points the rest of the game asks for (doors, seats, lamps).
# Until a modeller's part arrives in assets/models/camp/, the place is put together here.

const Layout := preload("res://src/world/camp_layout.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const Scrap := preload("res://src/world/camp_scrap.gd")
const Flora := preload("res://src/world/flora.gd")
const BRUSH := "res://assets/park/camp/brush.json"

# The table of the last supper (ending_stage.gd) for people drawn at 2.4 times their model. In Camp they
# are drawn at 1.6, so that a pilot is no bigger than their ball, and the table goes with them.
const TABLE_SIZE := 1.6 / 2.4
const TABLE_TOP := 1.5
const SEAT_Y := 1.14
const STOVE := "res://assets/models/camp/people/moss_place.glb"
const STOVE_THINGS := "res://assets/models/camp/people/stove_things.glb"
const TINS: Array[String] = ["res://assets/models/camp/story/lunch_tin_string.glb", "res://assets/models/camp/story/lunch_tin_closed.glb"]
const STOVE_SIZE := 1.6
const CUP := "res://assets/models/camp/story/story_cup.glb"
const CLOCK := "res://assets/models/camp/story/time_clock.glb"
const LOW_STOOL := "res://assets/models/camp/people/low_stool.glb"
const CARD := "res://assets/textures/camp/story/punch_card.png"
# How much higher than its model the tea stands, so that it shows over the rim.
const TEA_UP := 0.018
# In the metres of the stove's model: the cup on the bench, the clock on its shelf, and in the clock's own metres
# the middle and size of the card in its slot.
const CUP_AT := Vector3(0.76, 0.90, 0.288)
const CLOCK_AT := Vector3(1.66, 0.80, -0.08)
const CARD_AT := Vector3(0.0, 0.365, 0.176)
const CARD_SIZE := Vector2(0.11, 0.13)
const PYLON_X := 6.3
const PYLON_BAYS := [1.0, 3.3, 5.5, 7.5, 9.3, 10.9]
const CRADLE_R := 3.0
# The lane: half its width, the bend and angle of its kicker, and how far beyond the lip the rings hang.
const LANE_HALF := 2.55
const KICK_R := 6.8
const LIP_DEG := 45.0
const RINGS_M := 8.0
# Each ring: across, up from where a ball leaves the lip, and how wide it is inside.
const RINGS := {"ring_30": [0.0, -0.6, 2.6], "ring_50": [-1.85, 4.2, 1.85], "ring_100": [1.95, 4.1, 1.45]}
# Across, half as high, and along the boiler.
const FLAMES := Vector3(2.1, 1.05, 2.7)

var root: Node3D
var ground
var places := {}
var bulbs: Array[Vector3] = []
var arms: Array[Node3D] = []
var needles: Array[Node3D] = []
var gate_lamps: Array[Node3D] = []
var cups: Array[Node3D] = []
var trophies: Array[Node3D] = []
var stove_door: Node3D
# The fire's light: on the ground before the door, and in the firebox.
var stove_glows: Array[Decal] = []
var tins: Array[Node3D] = []
var cup: Node3D
var clock: Node3D
var card: MeshInstance3D


# The yard is made in the pieces handed back, each short enough for one frame.
func pieces(under: Node3D, land) -> Array[Callable]:
	root = under
	ground = land
	var out: Array[Callable] = []
	for key: String in Kit.MATERIALS:
		out.append(Kit.material.bind(key))
	out.append_array([_cradle, _table, _fire, _bulb_string, _wagon, _gate, _lockers, _moss, _generator, _stove, _music, _radio, _trophies,
		_book, _board, _pen, _lane, _slab, _flatcar, _stools, _leaves, _dust])
	out.append_array(Scrap.pieces(root, ground))
	var stands := {}
	for stand: Array in Layout.TREES + JSON.parse_string(FileAccess.get_file_as_string(BRUSH)):
		stands.get_or_add(stand[0], []).append(stand)
	for kind: String in stands:
		out.append(_grow.bind(stands[kind]))
	return out


# The files all this is made of, for whoever reads them in beforehand.
static func files() -> Array[String]:
	var out: Array[String] = [STOVE, STOVE_THINGS, CUP, CLOCK, LOW_STOOL]
	out.append_array(TINS)
	out.append_array(Kit.files())
	for stand: Array in Layout.TREES + JSON.parse_string(FileAccess.get_file_as_string(BRUSH)):
		var model: String = Flora.Rows.SPECIES[stand[0]].model
		if model not in out:
			out.append(model)
	return out


func _grow(stands: Array) -> void:
	var flora := Flora.build(root, stands, func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, ground.height(x, z) + lift, z))
	flora.shade(Vector3(0.62, 0.52, 0.55), Vector3(0.74, 0.58, 0.46))
	flora.hold_detail(2.4)


# What the cottonwood dropped this autumn: the wind laid it in lines across its way, and against whatever stood in it.
func _leaves() -> void:
	const MANY := 2300
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var tree := Vector2(Layout.OLD_TREE[1], Layout.OLD_TREE[2])
	var wind: Vector2 = Flora.WIND
	var rows: Array[Array] = []
	for k in 30:
		var t := rng.randf()
		var mid := tree + wind * lerpf(1.5, 27.0, t * t) + wind.orthogonal() * rng.randf_range(-7.5, 7.5) * (0.6 + 0.8 * t)
		rows.append([mid, wind.orthogonal().rotated(rng.randf_range(-0.45, 0.45)), rng.randf_range(0.7, 2.2), rng.randf_range(0.07, 0.2)])
	# Against the upwind side of the lying rails, the reel, the poles and the table's trestles.
	for stop: Array in [[-10.4, 18.0, 2.4], [-31.3, 4.7, 0.8], [-6.7, -2.0, 0.4], [-12.5, -9.4, 0.4], [-15.2, -5.4, 1.2], [-11.6, -4.4, 1.2]]:
		rows.append([Vector2(stop[0], stop[1]), wind.orthogonal(), stop[2], 0.14])
	var at: Array[Transform3D] = []
	for i in MANY:
		var spot := tree + Vector2.from_angle(rng.randf() * TAU) * 13.0 * sqrt(rng.randf()) + wind * 3.0
		if i % 5 != 0:
			var row: Array = rows[rng.randi() % rows.size()]
			var along := rng.randf_range(-1.0, 1.0)
			spot = row[0] + (row[1] as Vector2) * along * row[2] + wind * (rng.randfn(0.0, row[3]) + 0.25 * along * along)
		var lie := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, rng.randf_range(-0.4, 0.4))
		at.append(Transform3D(lie.scaled(Vector3.ONE * rng.randf_range(0.7, 1.25)), Vector3(spot.x, ground.height(spot.x, spot.y) + rng.randf_range(0.015, 0.05), spot.y)))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _leaf()
	multi.instance_count = at.size()
	for i in at.size():
		multi.set_instance_transform(i, at[i])
		multi.set_instance_color(i, Color(0.62, 0.27, 0.05).lerp(Color(0.22, 0.09, 0.05), rng.randf() * rng.randf_range(0.4, 1.0)))
	var view := MultiMeshInstance3D.new()
	view.name = "Leaves"
	view.multimesh = multi
	view.visibility_range_end = 75.0
	view.visibility_range_end_margin = 12.0
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)


# What the last ball stirred up still hangs over the road, thickest where the gate's lamps catch it.
func _dust() -> void:
	const BANKS := 16
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	var haze := ShaderMaterial.new()
	haze.shader = load("res://assets/park/camp/camp_dust.gdshader")
	haze.set_shader_parameter("home", ground.global_position)
	var bank := QuadMesh.new()
	bank.material = haze
	multi.mesh = bank
	multi.instance_count = BANKS
	for k in BANKS:
		var z := lerpf(18.0, -80.0, (k + rng.randf()) / BANKS)
		var x := rng.randfn(0.0, 3.5)
		var wide := rng.randf_range(13.0, 23.0)
		var high := rng.randf_range(2.2, 4.4)
		multi.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(wide, high, 1.0)), Vector3(x, ground.height(x, z) + high * 0.36, z)))
		multi.set_instance_custom_data(k, Color(rng.randf(), 0.0, 0.0))
	var view := MultiMeshInstance3D.new()
	view.name = "Dust"
	view.multimesh = multi
	view.custom_aabb = AABB(Vector3(-24.0, -2.0, -100.0), Vector3(48.0, 12.0, 130.0))
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)


# One dry cottonwood leaf, a hand across: wide at the stalk, folded along its rib, its tip curled up.
static func _leaf() -> ArrayMesh:
	const EDGE := [Vector2(0.0, -0.45), Vector2(0.42, -0.36), Vector2(0.55, -0.02), Vector2(0.34, 0.34), Vector2(0.0, 0.62)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for k in EDGE.size() - 1:
			for point: Vector2 in [Vector2.ZERO, EDGE[k], EDGE[k + 1]]:
				st.set_color(Color.WHITE if point != Vector2.ZERO else Color(0.7, 0.66, 0.6))
				st.set_normal(Vector3(-0.45 * side, 1.0, 0.0).normalized())
				st.add_vertex(Vector3(side * point.x, 0.34 * absf(point.x) + 0.3 * maxf(point.y, 0.0) ** 2.0, point.y) * 0.105)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.85
	st.set_material(paint)
	return st.commit()


# The old crane's boom, which turns on its mast. "Load" hangs from its tip.
func boom() -> Node3D:
	return root.get_node_or_null("Scrap/Derrick1/Boom")


# The named point of a place, in Camp's own metres.
func point(id: String, label: String) -> Vector3:
	var holder: Node3D = places[id]
	return holder.transform * (holder.get_node("Sockets/" + label) as Node3D).position


func _hold(kit: Kit, id: String, points := {}, size := 1.0) -> Node3D:
	var at := Layout.spot(id)
	var holder := kit.finish(root, id.capitalize().replace(" ", ""), Layout.pose(id, ground.height(at.x, at.y)), true, size)
	var marks := Node3D.new()
	marks.name = "Sockets"
	holder.add_child(marks)
	for label: String in points:
		var mark := Marker3D.new()
		mark.name = label
		mark.position = points[label] * size
		marks.add_child(mark)
	places[id] = holder
	return holder


# A part that moves on its own: made in metres of `at`, which is where it hangs or turns.
func _part(kit: Kit, holder: Node3D, label: String, at := Transform3D.IDENTITY) -> Node3D:
	return kit.finish(holder, label, at)


# How far the ground at a place's own x and z lies above or below its middle.
func _drop(id: String, x: float, z: float, size := 1.0) -> float:
	var at := Layout.pose(id) * (Vector3(x, 0.0, z) * size)
	var mid := Layout.spot(id)
	return (ground.height(at.x, at.z) - ground.height(mid.x, mid.y)) / size


func _gate() -> void:
	var kit := Kit.new()
	for side: float in [-1.0, 1.0]:
		_pylon(kit, side)
	# The bed: sleepers, two rails that run out to meet the ball, a trough worn bright.
	for k in 11:
		kit.box(Vector3(4.6, 0.2, 0.34), Transform3D(Basis(Vector3.UP, 0.03 * sin(k * 2.7)), Vector3(0.1 * sin(k * 1.9), 0.0, 6.6 - k * 1.05)), "timber")
	for side: float in [-1.0, 1.0]:
		kit.bar(Vector3(side * 1.42, 0.14, 7.4), Vector3(side * 1.42, 0.14, -4.2), 0.14, 0.2, "worn")
		kit.bar(Vector3(side * 2.35, 0.42, 3.4), Vector3(side * 2.35, 0.42, -3.6), 0.34, 0.6, "iron", true)
		kit.bar(Vector3(side * 2.35, 0.76, 3.5), Vector3(side * 2.35, 0.76, -3.7), 0.52, 0.09, "plate")
		# Old rail on posts, laid like a funnel, so that a ball coming in askew runs along it into the bed.
		var flare := [Vector3(side * 2.40, 0.0, 3.3), Vector3(side * 2.95, 0.0, 8.0), Vector3(side * 5.2, 0.0, 16.5)]
		for k in 2:
			var from: Vector3 = flare[k] + Vector3.UP * _drop("gate", flare[k].x, flare[k].z)
			var to: Vector3 = flare[k + 1] + Vector3.UP * _drop("gate", flare[k + 1].x, flare[k + 1].z)
			for high: float in [0.52, 1.12]:
				kit.bar(from + Vector3.UP * high, to + Vector3.UP * high, 0.16, 0.24, "iron")
				kit.bar(from + Vector3.UP * (high + 0.13), to + Vector3.UP * (high + 0.13), 0.12, 0.05, "worn")
			kit.solid_bar(from + Vector3.UP * 0.62, to + Vector3.UP * 0.62, 0.24, 1.5)
			for share: float in [0.08, 0.5, 0.92]:
				kit.box(Vector3(0.28, 1.9, 0.28), Transform3D(Basis(Vector3.BACK, side * -0.06), from.lerp(to, share) + Vector3(side * 0.24, 0.42, 0.0)), "timber")
		# Pressure cylinders along both sides, with their rods to the axle.
		kit.rod(Vector3(side * 4.15, 0.62, 3.1), Vector3(side * 4.15, 0.62, -1.5), 0.44, "plate", 16, -1.0, true)
		for z: float in [3.1, 1.5, 0.0, -1.5]:
			kit.rod(Vector3(side * 4.15, 0.62, z - 0.07), Vector3(side * 4.15, 0.62, z + 0.07), 0.53, "iron", 16)
		kit.rod(Vector3(side * 4.15, 0.62, -1.5), Vector3(side * 4.15, 0.62, -3.0), 0.13, "worn", 10)
		kit.box(Vector3(0.6, 0.7, 0.35), Transform3D(Basis.IDENTITY, Vector3(side * 4.15, 0.55, -3.1)), "iron")
		for z: float in [2.4, -2.4]:
			kit.box(Vector3(0.46, 1.0, 0.7), Transform3D(Basis.IDENTITY, Vector3(side * 3.0, 0.5, z)), "iron", true)
	for z: float in [2.9, 1.0, -1.0, -2.9]:
		kit.arc(Vector3(0.0, 1.3, z), Vector3.RIGHT, Vector3.UP, 1.36, 207.0, 333.0, 0.34, 0.1, "worn", false, 9)
	# The feed: from the boiler over the ground to both cylinders.
	kit.rod(Vector3(8.9, 1.2, -1.2), Vector3(5.2, 0.9, -1.9), 0.13, "iron")
	kit.rod(Vector3(5.2, 0.9, -1.9), Vector3(4.15, 0.95, -0.8), 0.13, "iron")
	kit.rod(Vector3(5.2, 0.32, -4.3), Vector3(-5.0, 0.32, -4.3), 0.13, "iron")
	kit.rod(Vector3(5.2, 0.9, -1.9), Vector3(5.2, 0.32, -4.3), 0.13, "iron")
	kit.rod(Vector3(-5.0, 0.32, -4.3), Vector3(-4.15, 0.95, -0.8), 0.13, "iron")
	_boiler(kit, Vector3(10.6, 0.0, -1.6))
	_cable(kit, Vector3(-PYLON_X, 10.9, 0.0), Vector3(PYLON_X, 10.9, 0.0), 1.1, 0.035)
	var holder := _hold(kit, "gate", {
		"launch": Vector3(0.0, 1.05, 0.0), "launch_trigger": Vector3(0.0, 1.2, 1.6), "steam_a": Vector3(4.15, 1.1, 3.2),
		"steam_b": Vector3(-4.15, 1.1, 3.2), "steam_c": Vector3(10.6, 3.4, -2.8), "lamp_l": Vector3(-4.5, 7.35, 1.9), "lamp_r": Vector3(4.5, 7.35, 1.9)})
	for side: float in [-1.0, 1.0]:
		arms.append(_arm(holder, side))
		gate_lamps.append(_gate_lamp(holder, side))
	for row: Array in [[2.9, 0.0, 0.52], [2.0, 0.85, 0.36], [2.0, -0.75, 0.36]]:
		_gauge(holder, Vector3(-PYLON_X + 1.35 + 0.02 * row[0], row[0], 1.75 + row[1] * 0.02), row[1], row[2])


func _pylon(kit: Kit, side: float) -> void:
	var x := side * PYLON_X
	kit.box(Vector3(3.5, 1.5, 3.5), Transform3D(Basis(Vector3.UP, 0.04 * side), Vector3(x, 0.32, 0.0)), "concrete", true)
	kit.box(Vector3(2.7, 0.3, 2.7), Transform3D(Basis(Vector3.UP, 0.04 * side), Vector3(x, 1.12, 0.0)), "concrete")
	var corner := func(bay: int, k: int) -> Vector3:
		var half := lerpf(1.32, 0.5, (PYLON_BAYS[bay] - 1.0) / 9.9)
		return Vector3(x + half * (1.0 if k in [0, 3] else -1.0), PYLON_BAYS[bay], half * (1.0 if k < 2 else -1.0))
	for bay in PYLON_BAYS.size() - 1:
		for k in 4:
			var a: Vector3 = corner.call(bay, k)
			var b: Vector3 = corner.call(bay + 1, k)
			var c: Vector3 = corner.call(bay, (k + 1) % 4)
			var d: Vector3 = corner.call(bay + 1, (k + 1) % 4)
			kit.angle(a, b, 0.2, "iron", Vector3(0, 0, 1))
			kit.angle(b, d, 0.12, "iron")
			kit.angle(a, d, 0.1, "iron")
			if (bay + k) % 3 != 0:
				kit.angle(c, b, 0.1, "iron")
			kit.box(Vector3(0.44, 0.44, 0.05), Transform3D(Basis(Vector3.UP, 0.0 if k % 2 == 0 else PI * 0.5), b), "plate")
	# Its arms still carry what is left of the line's insulators.
	for turn: float in [-1.0, 1.0]:
		var out := Vector3(x + turn * 2.7, 9.6, 0.0)
		for z: float in [-0.5, 0.5]:
			kit.angle(Vector3(x, 9.3, z), out, 0.11, "iron")
			kit.angle(Vector3(x, 10.9, z * 0.9), out, 0.09, "iron")
		if turn == side or side > 0.0:
			for k in 5:
				kit.rod(out - Vector3.UP * (0.25 + k * 0.19), out - Vector3.UP * (0.33 + k * 0.19), 0.19, "concrete", 10, 0.1)
	kit.bar(Vector3(x - side * 0.8, 7.5, 0.7), _lamp_hook(side), 0.09, 0.09, "iron")


# Where the bracket of a pylon's work lamp ends.
func _lamp_hook(side: float) -> Vector3:
	return Vector3(side * (PYLON_X - 1.75), 7.95, 1.8)


# A deep dish: iron outside, bright tin inside, the bulb far back behind a wire guard. It hangs free.
func _gate_lamp(holder: Node3D, side: float) -> Node3D:
	var kit := Kit.new()
	var lamp := Transform3D(Basis.looking_at(Vector3(-side * 0.35, -0.72, 0.75)), Vector3(-side * 0.05, -0.62, 0.1))
	kit.rod(Vector3.ZERO, lamp * Vector3(0.0, 0.0, 0.55), 0.035, "iron", 8)
	kit.rod(Vector3(-0.09, 0.0, 0.0), Vector3(0.09, 0.0, 0.0), 0.075, "worn", 10)
	kit.rod(lamp * Vector3(0.0, 0.0, 0.62), lamp * Vector3(0.0, 0.0, 0.3), 0.15, "iron", 14)
	kit.rod(lamp * Vector3(0.0, 0.0, 0.32), lamp * Vector3(0.0, 0.0, -0.3), 0.2, "iron", 18, 0.62, false, false)
	kit.cup(lamp * Vector3(0.0, 0.0, 0.26), lamp * Vector3(0.0, 0.0, -0.3), 0.14, 0.59, "dish", 18)
	kit.rod(lamp * Vector3(0.0, 0.0, 0.2), lamp * Vector3(0.0, 0.0, 0.0), 0.09, "lamp", 12, 0.13)
	for k in 3:
		var across := Vector3(cos(k * PI / 3.0), sin(k * PI / 3.0), 0.0) * 0.6
		kit.rod(lamp * (across + Vector3(0.0, 0.0, -0.3)), lamp * (-across + Vector3(0.0, 0.0, -0.3)), 0.014, "iron", 5)
	return kit.finish(holder, "LampLeft" if side < 0.0 else "LampRight", Transform3D(Basis.IDENTITY, _lamp_hook(side)), false)


func _arm(holder: Node3D, side: float) -> Node3D:
	# Drawn closed over the ball, hung from its axle, then laid open.
	var kit := Kit.new()
	var axle := Vector3(side * 3.0, 0.95, 0.0)
	var centre := Vector3(0.0, 1.75, 0.0) - axle
	var out := Vector3.RIGHT * side
	for z: float in [2.4, 0.0, -2.4]:
		var from := centre + Vector3(0.0, 0.0, z)
		kit.arc(from, out, Vector3.UP, CRADLE_R + 0.2, -16.0, 74.0, 0.36, 0.36, "plate", true, 9)
		kit.arc(from, out, Vector3.UP, CRADLE_R + 0.42, -10.0, 68.0, 0.52, 0.06, "iron", false, 9)
		kit.arc(from, out, Vector3.UP, CRADLE_R - 0.02, -8.0, 74.0, 0.46, 0.06, "worn", false, 9)
		kit.rod(Vector3(0.0, 0.0, z - 0.36), Vector3(0.0, 0.0, z + 0.36), 0.36, "iron", 14)
		for turn: float in [6.0, 26.0, 46.0, 64.0]:
			var on := from + (out * cos(deg_to_rad(turn)) + Vector3.UP * sin(deg_to_rad(turn))) * (CRADLE_R + 0.47)
			for w: float in [-0.17, 0.17]:
				kit.box(Vector3.ONE * 0.08, Transform3D(Basis(Vector3.BACK, deg_to_rad(turn) * side), on + Vector3(0, 0, w)), "worn")
	for turn: float in [14.0, 40.0, 66.0]:
		var way := out * cos(deg_to_rad(turn)) + Vector3.UP * sin(deg_to_rad(turn))
		kit.bar(centre + way * (CRADLE_R + 0.2) + Vector3(0, 0, 2.7), centre + way * (CRADLE_R + 0.2) - Vector3(0, 0, 2.7), 0.16, 0.42, "iron", false, way)
	kit.rod(Vector3(0.0, 0.0, 2.95), Vector3(0.0, 0.0, -2.95), 0.17, "worn", 12)
	return kit.finish(holder, "ArmLeft" if side < 0.0 else "ArmRight", Transform3D(Basis.IDENTITY, axle))


func _boiler(kit: Kit, at: Vector3) -> void:
	kit.rod(at + Vector3(0, 1.75, 2.4), at + Vector3(0, 1.75, -2.4), 1.15, "plate", 22, -1.0, true)
	for z: float in [2.4, 1.2, 0.0, -1.2, -2.4]:
		kit.rod(at + Vector3(0, 1.75, z - 0.09), at + Vector3(0, 1.75, z + 0.09), 1.2, "iron", 22)
	kit.rod(at + Vector3(0, 1.75, 2.4), at + Vector3(0, 1.75, 2.72), 0.95, "iron", 22, 0.7)
	kit.box(Vector3(1.0, 0.75, 0.12), Transform3D(Basis.IDENTITY, at + Vector3(0.0, 1.45, 2.74)), "iron")
	for z: float in [1.6, -1.6]:
		kit.box(Vector3(2.5, 1.0, 0.7), Transform3D(Basis.IDENTITY, at + Vector3(0, 0.35, z)), "concrete")
	kit.rod(at + Vector3(0, 2.7, -1.2), at + Vector3(0, 3.35, -1.2), 0.32, "iron", 14, 0.24)
	kit.rod(at + Vector3(0, 2.7, 1.5), at + Vector3(0.1, 5.4, 1.5), 0.27, "iron", 14, 0.24)
	kit.rod(at + Vector3(0.1, 5.35, 1.5), at + Vector3(0.1, 5.5, 1.5), 0.33, "iron", 14)
	kit.rod(at + Vector3(-0.9, 2.3, -0.4), at + Vector3(-1.7, 1.2, 0.4), 0.13, "iron")


func _gauge(holder: Node3D, at: Vector3, across: float, radius: float) -> void:
	var kit := Kit.new()
	kit.rod(Vector3(0, 0, -0.2), Vector3(0, 0, 0.05), radius, "brass", 24)
	kit.rod(Vector3(0, 0, 0.05), Vector3(0, 0, 0.06), radius * 0.86, "canvas", 24)
	for k in 10:
		var a := deg_to_rad(225.0 - k * 30.0)
		var way := Vector3(cos(a), sin(a), 0.0)
		kit.bar(way * radius * 0.66 + Vector3(0, 0, 0.066), way * radius * 0.8 + Vector3(0, 0, 0.066), 0.025, 0.012, "iron")
	var face := kit.finish(holder, "Gauge", Transform3D(Basis(Vector3.UP, 0.25), at + Vector3(across, 0.0, 0.0)), false)
	kit.bar(Vector3(-radius * 0.16, 0, 0.08), Vector3(radius * 0.7, 0, 0.08), 0.04, 0.02, "iron")
	var needle := kit.finish(face, "Needle", Transform3D.IDENTITY, false)
	needles.append(needle)


# Where the ball stands overnight: two worn rails with a saddle bent into them, low enough to roll out of,
# under a lamp on a bracket.
func _cradle() -> void:
	var kit := Kit.new()
	for z: float in [-1.25, 0.0, 1.25]:
		kit.box(Vector3(2.9, 0.16, 0.3), Transform3D(Basis(Vector3.UP, 0.05 * z), Vector3(0.04 * z, 0.02, z)), "timber")
	for side: float in [-1.0, 1.0]:
		kit.bar(Vector3(side * 1.12, 0.10, -1.5), Vector3(side * 1.12, 0.10, 1.5), 0.17, 0.03, "iron")
		kit.bar(Vector3(side * 1.12, 0.16, -1.5), Vector3(side * 1.12, 0.16, 1.5), 0.04, 0.12, "iron")
		kit.bar(Vector3(side * 1.12, 0.235, -1.5), Vector3(side * 1.12, 0.235, 1.5), 0.085, 0.045, "iron")
		for z: float in [-0.62, 0.62]:
			kit.arc(Vector3(0.0, 1.12, z), Vector3.RIGHT, Vector3.UP, 1.18, 270.0 + side * 24.0 - 18.0, 270.0 + side * 24.0 + 18.0, 0.2, 0.05, "iron", false, 9)
			kit.bar(Vector3(side * 0.82, 0.08, z), Vector3(side * 0.98, 0.5, z), 0.13, 0.13, "iron")
		kit.box(Vector3(0.34, 0.3, 0.3), Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(side * 0.5, 0.12, -1.02)), "timber")
	# The lamp's arm comes from the pole of the bulbs beside it, stayed with a wire.
	var pole := Vector3(1.75, 0.0, 0.77)
	var tip := Vector3(0.0, 4.2, 0.0)
	kit.rod(pole + Vector3.UP * 3.95, tip, 0.04, "iron", 8)
	kit.rod(pole + Vector3.UP * 4.55, tip, 0.012, "iron", 5)
	kit.rod(tip, tip + Vector3.DOWN * 0.28, 0.016, "iron", 5)
	kit.rod(Vector3(0.0, 3.92, 0.0), Vector3(0.0, 3.80, 0.0), 0.07, "iron", 14, 0.12)
	kit.cup(Vector3(0.0, 3.82, 0.0), Vector3(0.0, 3.62, 0.0), 0.12, 0.42, "plate", 20)
	kit.rod(Vector3(0.0, 3.80, 0.0), Vector3(0.0, 3.62, 0.0), 0.05, "bulb", 12, 0.075)
	_hold(kit, "cradle", {"ball": Vector3.ZERO, "lamp": Vector3(0.0, 3.55, 0.0)})


func _table() -> void:
	var kit := Kit.new()
	# The deck of an old sluice gate, ribs down, one guide wheel still on it.
	for k in 3:
		kit.box(Vector3(12.4, 0.12, 0.52), Transform3D(Basis(Vector3.UP, 0.004 * (k - 1)), Vector3(0.05 * (k - 1), TABLE_TOP - 0.06, (k - 1) * 0.55)), "plank")
	for z: float in [-0.7, 0.7]:
		kit.box(Vector3(12.3, 0.2, 0.12), Transform3D(Basis.IDENTITY, Vector3(0.0, TABLE_TOP - 0.22, z)), "plate")
	for k in 9:
		kit.box(Vector3(0.1, 0.18, 1.4), Transform3D(Basis.IDENTITY, Vector3(-5.6 + k * 1.4, TABLE_TOP - 0.21, 0.0)), "plate")
	kit.rod(Vector3(6.2, TABLE_TOP - 0.25, 0.55), Vector3(6.42, TABLE_TOP - 0.25, 0.55), 0.34, "iron", 18)
	for x: float in [-4.9, 0.1, 4.8]:
		for z: float in [-0.55, 0.55]:
			for turn: float in [-1.0, 1.0]:
				kit.bar(Vector3(x + turn * 0.55, _drop("table", x, z, TABLE_SIZE) - 0.1, z), Vector3(x + turn * 0.08, TABLE_TOP - 0.3, z * 0.8), 0.2, 0.2, "timber")
		kit.bar(Vector3(x, TABLE_TOP - 0.4, -0.75), Vector3(x, TABLE_TOP - 0.4, 0.75), 0.24, 0.2, "timber")
	var points := {}
	for k in Layout.SEATS.size():
		var x: float = Layout.SEATS[k][0]
		var side: float = Layout.SEATS[k][1]
		points["seat_%d" % k] = Vector3(x, SEAT_Y, side * 1.62)
		points["cup_%d" % k] = Vector3(x + 0.35, TABLE_TOP, side * 0.5)
	# Rails on sleepers with a plank, and cable reels where one person sits.
	for row: Array in [[-3.0, -1.62, 5.2], [3.2, -1.62, 5.0], [-3.1, 1.62, 2.6], [1.9, 1.62, 4.4]]:
		var y := _drop("table", row[0], row[1], TABLE_SIZE)
		kit.box(Vector3(row[2], 0.1, 0.62), Transform3D(Basis(Vector3.UP, 0.01), Vector3(row[0], SEAT_Y - 0.05, row[1])), "plank", true)
		kit.box(Vector3(row[2] + 0.3, 0.2, 0.14), Transform3D(Basis.IDENTITY, Vector3(row[0], SEAT_Y - 0.2, row[1])), "iron")
		for turn: float in [-0.4, 0.4]:
			for lift in 3:
				kit.box(Vector3(0.38, 0.32, 0.86 - lift * 0.05), Transform3D(Basis(Vector3.UP, 0.09 * sin(lift * 2.0 + turn * 7.0)), Vector3(row[0] + turn * row[2], y + 0.06 + lift * 0.32, row[1])), "timber")
	# Supper: kettle, pan, bread board, cups.
	kit.rod(Vector3(-0.6, TABLE_TOP, -0.05), Vector3(-0.6, TABLE_TOP + 0.42, -0.05), 0.3, "iron", 16, 0.22)
	kit.arc(Vector3(-0.6, TABLE_TOP + 0.42, -0.05), Vector3.RIGHT, Vector3.UP, 0.24, 0.0, 180.0, 0.03, 0.03, "iron")
	kit.rod(Vector3(2.7, TABLE_TOP, 0.12), Vector3(2.7, TABLE_TOP + 0.2, 0.12), 0.42, "iron", 18, 0.5)
	kit.box(Vector3(0.95, 0.06, 0.5), Transform3D(Basis(Vector3.UP, 0.3), Vector3(-2.8, TABLE_TOP + 0.03, 0.1)), "plank")
	var body := _hold(kit, "table", points, TABLE_SIZE)
	for k in Layout.SEATS.size():
		var cup := Kit.new()
		cup.rod(Vector3.ZERO, Vector3.UP * 0.2, 0.09, "brass" if k % 2 == 0 else "canvas", 12, 0.11)
		cup.rod(Vector3.UP * 0.185, Vector3.UP * 0.19, 0.095, "iron", 12)
		cup.arc(Vector3(0.1, 0.11, 0.0), Vector3.RIGHT, Vector3.UP, 0.06, -90.0, 90.0, 0.025, 0.02, "iron", false, 6)
		cups.append(cup.finish(body, "Cup%d" % k, Transform3D(Basis(Vector3.UP, k * 2.1), points["cup_%d" % k] * TABLE_SIZE), true, TABLE_SIZE))
	_solid_box(body, Vector3(12.4, 1.5, 1.7) * TABLE_SIZE, Vector3(0.0, 0.75, 0.0) * TABLE_SIZE)
	# One seat more, at the end towards the road.
	var stool := Vector3(7.5, 0.0, 0.05) * TABLE_SIZE
	stool.y = _drop("table", 7.5, 0.05, TABLE_SIZE) * TABLE_SIZE
	_model(LOW_STOOL, body, Transform3D(Basis(Vector3.UP, 1.63).scaled(Vector3.ONE * STOVE_SIZE), stool))
	_solid_box(body, Vector3(0.56, 0.30, 0.72) * STOVE_SIZE, stool + Vector3(0.0, 0.15 * STOVE_SIZE, 0.0))


func _solid_box(holder: Node3D, size: Vector3, at: Vector3) -> void:
	var body := Kit.Recipes.solid_body(holder)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	body.add_child(collider)


func _fire() -> void:
	var kit := Kit.new()
	# Half a boiler on its back, on stones, with the kettle's crane beside it.
	for k in 5:
		kit.arc(Vector3(0.0, 1.35, -1.2 + k * 0.6), Vector3.RIGHT, Vector3.UP, 1.05, 184.0, 356.0, 0.62, 0.05, "plate", false, 14)
	for z: float in [-1.5, 0.0, 1.5]:
		kit.arc(Vector3(0.0, 1.35, z), Vector3.RIGHT, Vector3.UP, 1.1, 182.0, 358.0, 0.14, 0.09, "iron", false, 14)
	for z: float in [-1.5, 1.5]:
		kit.rod(Vector3(0.0, 0.82, z - 0.03), Vector3(0.0, 0.82, z + 0.03), 0.62, "plate", 16)
	for k in 7:
		var a := k * 2.4
		var log_at := Vector3(0.3 * sin(a), 0.62 + 0.09 * (k % 4), 0.25 * cos(a * 1.7))
		var way := Vector3(sin(a * 0.7) * 0.45, 0.12 * sin(a), 1.0).normalized()
		kit.rod(log_at - way * 0.95, log_at + way * 0.95, 0.11, "timber", 8, 0.08)
	for k in 9:
		kit.box(Vector3.ONE * (0.16 + 0.05 * sin(k * 3.1)), Transform3D(Basis(Vector3(1, 1, 0).normalized(), k * 1.3), Vector3(0.36 * sin(k * 2.1), 0.5, -1.0 + k * 0.25)), "ember")
	kit.rod(Vector3(1.75, -0.3, -0.5), Vector3(1.75, 2.9, -0.5), 0.075, "iron")
	kit.rod(Vector3(1.75, 2.85, -0.5), Vector3(0.15, 2.95, -0.1), 0.055, "iron")
	var kettle := Kit.new()
	kettle.rod(Vector3.ZERO, Vector3(0.0, -0.58, 0.0), 0.02, "iron", 6)
	kettle.rod(Vector3(0.0, -0.98, 0.0), Vector3(0.0, -0.58, 0.0), 0.27, "iron", 14, 0.2)
	for k in 14:
		var row := 0 if k < 6 else 1 if k < 11 else 2
		var step := k if row == 0 else k - 6 if row == 1 else k - 11
		kit.rod(Vector3(-2.7 + 0.05 * sin(k), 0.14 + row * 0.24, -0.9 + step * 0.29 + row * 0.14),
			Vector3(-4.1 + 0.12 * sin(k * 2.0), 0.14 + row * 0.24, -0.9 + step * 0.29 + row * 0.14), 0.13, "timber", 8, 0.11)
	var holder := _hold(kit, "fire", {"light_0": Vector3(0.0, 1.9, 0.0), "fire": Vector3(0.0, 0.75, 0.0)})
	_part(kettle, holder, "Kettle", Transform3D(Basis.IDENTITY, Vector3(0.2, 2.93, -0.1)))
	_solid_box(holder, Vector3(2.4, 1.4, 3.2), Vector3(0.0, 0.7, 0.0))
	var flames := MeshInstance3D.new()
	flames.name = "Flames"
	var room := BoxMesh.new()
	room.size = Vector3(1.0, 2.0, 1.0)
	flames.mesh = room
	flames.position = Vector3(0.0, 0.62 + FLAMES.y, 0.0)
	flames.scale = FLAMES
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var burn := ShaderMaterial.new()
	burn.shader = load("res://assets/park/camp/camp_fire.gdshader")
	flames.material_override = burn
	holder.add_child(flames)
	_smoke(holder, Vector3(0.36, 2.32, -0.1), Vector2(1.5, 2.3))
	_smoke(holder, Vector3(-0.1, 2.2, 0.35), Vector2(3.2, 6.5), Color(0.58, 0.50, 0.50), 0.26)


# A thread of steam or smoke that stands over `foot`.
func _smoke(holder: Node3D, foot: Vector3, size: Vector2, tint := Color(0.86, 0.72, 0.64), thick := 0.42, blown_m := 0.55, curls := 1.0) -> void:
	var steam := MeshInstance3D.new()
	steam.name = "Steam"
	var card := QuadMesh.new()
	card.size = size
	steam.mesh = card
	steam.position = foot + Vector3.UP * size.y * 0.5
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.extra_cull_margin = 1.5
	var wisp := ShaderMaterial.new()
	wisp.shader = load("res://assets/park/camp/camp_steam.gdshader")
	wisp.set_shader_parameter("tint", tint)
	wisp.set_shader_parameter("thick", thick)
	wisp.set_shader_parameter("blown_m", blown_m)
	wisp.set_shader_parameter("curls", curls)
	steam.material_override = wisp
	holder.add_child(steam)


func _wagon() -> void:
	var kit := Kit.new()
	const LONG := 9.4
	const DEEP := 3.5
	const FLOOR := 1.25
	const HIGH := 3.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for z: float in [-1.45, 1.45]:
		kit.box(Vector3(LONG + 0.5, 0.34, 0.2), Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR - 0.17, z)), "plate")
	for x: float in [-4.9, 4.9]:
		kit.box(Vector3(0.22, 0.42, DEEP + 0.1), Transform3D(Basis.IDENTITY, Vector3(x, FLOOR - 0.17, 0.0)), "plate")
		for z: float in [-1.0, 1.0]:
			kit.rod(Vector3(x, FLOOR - 0.15, z), Vector3(x + signf(x) * 0.45, FLOOR - 0.15, z), 0.13, "iron", 10, 0.24)
	# Boards, each a little different; the door and the windows are left out of them.
	for face: float in [-1.0, 1.0]:
		var x := -LONG * 0.5
		while x < LONG * 0.5 - 0.02:
			var wide := minf(rng.randf_range(0.26, 0.36), LONG * 0.5 - x)
			var mid := x + wide * 0.5
			var spans := [[FLOOR, FLOOR + HIGH]]
			if face > 0.0 and mid > 0.9 and mid < 2.5:
				spans = [[FLOOR + 2.55, FLOOR + HIGH]]
			elif face > 0.0 and absf(mid + 2.2) < 0.95:
				spans = [[FLOOR, FLOOR + 1.05], [FLOOR + 2.35, FLOOR + HIGH]]
			for span: Array in spans:
				var low: float = span[0] - (rng.randf() * 0.12 if span[0] == FLOOR else 0.0)
				kit.box(Vector3(wide - 0.02, span[1] - low, 0.07), Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.006, 0.006)),
					Vector3(mid, (span[1] + low) * 0.5, face * (DEEP * 0.5 + rng.randf() * 0.02))), "plank")
			x += wide
	for x: float in [-LONG * 0.5, LONG * 0.5]:
		for k in 11:
			kit.box(Vector3(0.07, HIGH + 0.3 * cos((k - 5) * 0.28), 0.3), Transform3D(Basis.IDENTITY, Vector3(x, FLOOR + HIGH * 0.5, (k - 5) * 0.32)), "plank")
	for x: float in [-4.72, 4.72]:
		for z: float in [-1.75, 1.75]:
			kit.box(Vector3(0.2, HIGH, 0.2), Transform3D(Basis.IDENTITY, Vector3(x, FLOOR + HIGH * 0.5, z)), "timber")
	for y: float in [FLOOR + 0.08, FLOOR + HIGH - 0.08]:
		kit.box(Vector3(LONG, 0.16, 0.12), Transform3D(Basis.IDENTITY, Vector3(0.0, y, 1.82)), "timber")
		kit.box(Vector3(LONG, 0.16, 0.12), Transform3D(Basis.IDENTITY, Vector3(0.0, y, -1.82)), "timber")
	# The round tin roof in overlapping sheets, and the stove pipe.
	for k in 6:
		var from := -4.95 + k * 1.65
		var rows := []
		for j in 13:
			var a := deg_to_rad(lerpf(148.0, 32.0, j / 12.0))
			var line := []
			for i in 2:
				line.append(Vector3(from + i * 1.72, FLOOR + HIGH - 1.0 + 2.05 * sin(a) + 0.015 * (k % 2) + 0.02 * i, 2.35 * cos(a)))
			rows.append(line)
		kit.sheet(rows, "plate")
	kit.rod(Vector3(3.4, FLOOR + HIGH + 0.7, -0.7), Vector3(3.45, FLOOR + HIGH + 2.2, -0.7), 0.16, "iron", 12)
	kit.rod(Vector3(3.45, FLOOR + HIGH + 2.25, -0.7), Vector3(3.45, FLOOR + HIGH + 2.45, -0.7), 0.3, "iron", 12, 0.04)
	# One window is lit, its panes held by thin bars.
	for x: float in [-3.12, -2.2, -1.28]:
		kit.box(Vector3(0.1 if x != -2.2 else 0.05, 1.4, 0.1), Transform3D(Basis.IDENTITY, Vector3(x, FLOOR + 1.7, 1.76)), "timber")
	for y: float in [1.05, 1.7, 2.35]:
		kit.box(Vector3(1.9, 0.1 if y != 1.7 else 0.05, 0.1), Transform3D(Basis.IDENTITY, Vector3(-2.2, FLOOR + y, 1.76)), "timber")
	# The door stands a hand open.
	var door := Kit.new()
	for k in 5:
		door.box(Vector3(0.3, 2.5, 0.06), Transform3D(Basis.IDENTITY, Vector3(0.16 + k * 0.31, 1.25, 0.0)), "plank")
	for y: float in [0.4, 2.0]:
		door.box(Vector3(1.5, 0.2, 0.05), Transform3D(Basis.IDENTITY, Vector3(0.78, y, 0.05)), "timber")
	kit.box(Vector3(LONG - 0.3, 0.05, DEEP - 0.2), Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR + 0.02, 0.0)), "plank")
	for step in 2:
		var y := _drop("wagon", 1.7, 2.6)
		kit.box(Vector3(1.9, 0.3, 0.55), Transform3D(Basis(Vector3.UP, 0.05 - step * 0.08), Vector3(1.7, y + 0.2 + step * 0.42, 2.95 - step * 0.55)), "timber")
	# Three axles hold it, sleepers the fourth corner.
	for x: float in [-3.3, 3.3]:
		if x < 0.0:
			kit.rod(Vector3(x, 0.62, -1.3), Vector3(x, 0.62, 1.3), 0.09, "iron")
			for z: float in [-1.2, 1.2]:
				kit.rod(Vector3(x, 0.62, z - 0.07), Vector3(x, 0.62, z + 0.07), 0.62, "iron", 22)
				kit.rod(Vector3(x, 0.62, z * 0.92 - 0.03), Vector3(x, 0.62, z * 0.92 + 0.03), 0.7, "worn", 22)
				kit.box(Vector3(0.7, 0.4, 0.2), Transform3D(Basis.IDENTITY, Vector3(x, 0.72, z * 1.18)), "iron")
		else:
			for k in 4:
				kit.box(Vector3(0.4 if k % 2 == 0 else 2.4, 0.27, 2.9 if k % 2 == 0 else 0.4), Transform3D(Basis(Vector3.UP, 0.05 * sin(k * 2.0)),
					Vector3(x, _drop("wagon", x, 0.0) + 0.12 + k * 0.27, 0.0 if k % 2 == 0 else 0.9)), "timber")
	var holder := _hold(kit, "wagon", {"window_light": Vector3(-2.2, FLOOR + 1.6, 2.6), "door_light": Vector3(1.7, FLOOR + 1.6, 0.6), "chimney": Vector3(3.45, FLOOR + HIGH + 2.5, -0.7)})
	_part(door, holder, "Door", Transform3D(Basis(Vector3.UP, -1.05), Vector3(0.9, FLOOR, 1.78)))
	var pane := MeshInstance3D.new()
	pane.name = "LitWindow"
	pane.mesh = QuadMesh.new()
	pane.mesh.size = Vector2(1.8, 1.24)
	pane.position = Vector3(-2.2, FLOOR + 1.7, 1.70)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lit := ShaderMaterial.new()
	lit.shader = load("res://assets/park/camp/camp_window.gdshader")
	pane.material_override = lit
	holder.add_child(pane)
	_smoke(holder, Vector3(3.45, FLOOR + HIGH + 1.9, -0.7), Vector2(3.0, 6.4), Color(0.78, 0.74, 0.80), 0.62)
	_solid_box(holder, Vector3(LONG + 0.2, 4.6, DEEP + 0.2), Vector3(0.0, 2.3, 0.0))


func _lockers() -> void:
	var kit := Kit.new()
	var doors := {}
	for k in 6:
		var x := -2.75 + k * 1.1
		kit.box(Vector3(1.06, 2.9, 1.0), Transform3D(Basis(Vector3.BACK, 0.004 * (k % 3 - 1)), Vector3(x, 1.65, -0.3)), "plate", true)
		var open := 0.7 if k == 1 else 0.0
		var door := Transform3D(Basis(Vector3.UP, -open), Vector3(x - 0.5, 1.65, 0.24))
		# Three of them fly open when the ball comes in.
		var on := kit
		if k in [0, 3, 4]:
			on = Kit.new()
			doors[k] = [on, door]
			door = Transform3D.IDENTITY
		on.box(Vector3(0.98, 2.74, 0.05), door * Transform3D(Basis.IDENTITY, Vector3(0.5, 0.0, 0.0)), "iron")
		for y: float in [0.95, 1.05, 1.15]:
			on.box(Vector3(0.5, 0.03, 0.03), door * Transform3D(Basis.IDENTITY, Vector3(0.5, y, 0.04)), "plate")
		on.box(Vector3(0.05, 0.3, 0.09), door * Transform3D(Basis.IDENTITY, Vector3(0.85, 0.0, 0.05)), "worn")
	kit.box(Vector3(7.0, 0.22, 1.3), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, -0.2)), "timber")
	# Block under the bearer, down to wherever the ground is. It and the turntable stay when the rest goes up.
	var stays := Kit.new()
	for x: float in [-3.1, -1.05, 1.05, 3.1]:
		var foot := minf(minf(_drop("lockers", x, 0.35), _drop("lockers", x, -0.75)), 0.0) - 0.15
		stays.box(Vector3(0.55, -foot, 1.2), Transform3D(Basis.IDENTITY, Vector3(x, foot * 0.5, -0.2)), "concrete")
	for x: float in [-3.7, 3.7]:
		kit.rod(Vector3(x, _drop("lockers", x, 2.2) - 0.3, 2.2), Vector3(x, 3.7, 2.2), 0.08, "iron")
		kit.rod(Vector3(x, _drop("lockers", x, -1.0) - 0.3, -1.0), Vector3(x, 4.3, -1.0), 0.08, "iron")
		kit.rod(Vector3(x, 3.68, 2.5), Vector3(x, 4.34, -1.3), 0.06, "iron")
	for k in 7:
		var rows := []
		for j in 2:
			var line := []
			for i in 9:
				line.append(Vector3(-4.1 + k * 1.17 + i * 0.15, lerpf(3.72, 4.4, j) + 0.035 * (i % 2) + 0.01 * (k % 2), lerpf(2.7, -1.5, j)))
			rows.append(line)
		kit.sheet(rows, "plate")
	# The turntable lies clear of the highest ground under it.
	var plate := 0.0
	for k in 12:
		plate = maxf(plate, _drop("lockers", 1.7 * sin(k * TAU / 12.0), 4.2 + 1.7 * cos(k * TAU / 12.0)) + 0.07)
	stays.rod(Vector3(0.0, plate - 0.4, 4.2), Vector3(0.0, plate, 4.2), 1.6, "plate", 28)
	stays.arc(Vector3(0.0, plate - 0.02, 4.2), Vector3.RIGHT, Vector3.BACK, 1.6, 0.0, 360.0, 0.1, 0.12, "worn", false, 28)
	var holder := _hold(kit, "lockers", {"interact": Vector3(0.0, 1.1, 4.2), "lamp": Vector3(0.0, 3.4, 1.6)})
	_part(stays, holder, "Foot")
	for k: int in doors:
		_part(doors[k][0], holder, "Door%d" % k, doors[k][1])


func _moss() -> void:
	var kit := Kit.new()
	var tops := [Vector3(-4.2, 4.3, 3.0), Vector3(4.2, 3.7, 3.2), Vector3(4.1, 4.9, -2.9), Vector3(-4.1, 5.2, -2.8)]
	for top: Vector3 in tops:
		var foot := Vector3(top.x * 1.03, _drop("moss", top.x, top.z) - 0.3, top.z * 1.03)
		kit.rod(foot, top + Vector3.UP * 0.25, 0.13, "timber", 9, 0.1, true)
		kit.rod(top, Vector3(top.x * 1.6, _drop("moss", top.x * 1.6, top.z * 1.6), top.z * 1.6), 0.02, "iron", 5)
	var rows := []
	for j in 15:
		var line := []
		for i in 15:
			var u := i / 14.0
			var v := j / 14.0
			var at: Vector3 = tops[0].lerp(tops[1], u).lerp(tops[3].lerp(tops[2], u), v)
			at.y -= 0.85 * sin(u * PI) * sin(v * PI) + 0.05 * sin(u * 19.0 + v * 7.0) * sin(v * PI)
			var pull := 0.34 * (sin(u * PI) * (0.5 - v) * 2.0)
			var pull_x := 0.34 * (sin(v * PI) * (0.5 - u) * 2.0)
			line.append(at + Vector3(pull_x, 0.0, -pull))
		rows.append(line)
	kit.sheet(rows, "canvas")
	# The lantern over the bench, on a hook from the middle of the canvas.
	kit.rod(Vector3(0.2, 3.62, 0.5), Vector3(0.2, 3.2, 0.5), 0.014, "iron", 5)
	kit.rod(Vector3(0.2, 3.2, 0.5), Vector3(0.2, 3.1, 0.5), 0.05, "iron", 12, 0.17)
	kit.rod(Vector3(0.2, 3.1, 0.5), Vector3(0.2, 2.82, 0.5), 0.12, "bulb", 12, 0.10)
	kit.rod(Vector3(0.2, 2.82, 0.5), Vector3(0.2, 2.74, 0.5), 0.16, "iron", 12)
	for k in 4:
		var side := Vector3(cos(k * PI * 0.5 + 0.4), 0.0, sin(k * PI * 0.5 + 0.4)) * 0.15
		kit.rod(Vector3(0.2, 3.1, 0.5) + side, Vector3(0.2, 2.8, 0.5) + side, 0.012, "iron", 5)
	for x: float in [-1.9, 1.9]:
		kit.box(Vector3(0.9, 1.5, 1.2), Transform3D(Basis.IDENTITY, Vector3(x, 0.72, 0.0)), "plate", true)
		for y: float in [0.4, 0.85, 1.28]:
			kit.box(Vector3(0.8, 0.38, 0.04), Transform3D(Basis.IDENTITY, Vector3(x, y, 0.62)), "iron")
	kit.box(Vector3(4.9, 0.1, 1.45), Transform3D(Basis(Vector3.UP, 0.02), Vector3(0.0, 1.55, 0.0)), "plank", true)
	kit.box(Vector3(0.5, 0.42, 0.7), Transform3D(Basis(Vector3.UP, 0.4), Vector3(1.8, 1.8, 0.1)), "iron")
	kit.box(Vector3(1.2, 0.7, 0.55), Transform3D(Basis(Vector3.UP, -0.3), Vector3(-1.5, 1.94, -0.2)), "timber")
	_hold(kit, "moss", {"interact": Vector3(0.0, 1.0, 2.6), "seat": Vector3(0.0, 0.0, -1.5), "lamp": Vector3(0.0, 3.3, 0.2)})


# A small generator on a sled, its cable run to the bulbs, and the board to lie on under it.
func _generator() -> void:
	var kit := Kit.new()
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(0.24, 0.24, 2.7), Transform3D(Basis.IDENTITY, Vector3(x, _drop("generator", x, 0.0) + 0.42, 0.0)), "timber", true)
		for z: float in [-0.95, 0.95]:
			kit.box(Vector3(0.5, 0.42, 0.34), Transform3D(Basis(Vector3.UP, x * z * 0.1), Vector3(x, _drop("generator", x, z) + 0.12, z)), "timber")
	var deck := 0.62
	kit.box(Vector3(2.4, 0.1, 2.3), Transform3D(Basis.IDENTITY, Vector3(0.0, deck, 0.0)), "plate", true)
	kit.box(Vector3(1.2, 0.8, 0.95), Transform3D(Basis.IDENTITY, Vector3(-0.45, deck + 0.45, 0.1)), "iron", true)
	for k in 7:
		kit.box(Vector3(1.24, 0.03, 1.1), Transform3D(Basis.IDENTITY, Vector3(-0.45, deck + 0.24 + k * 0.095, 0.1)), "worn")
	kit.rod(Vector3(0.2, deck + 0.5, 0.1), Vector3(1.1, deck + 0.5, 0.1), 0.38, "plate", 20)
	for x: float in [0.32, 0.62, 0.95]:
		kit.rod(Vector3(x, deck + 0.5, 0.1), Vector3(x + 0.05, deck + 0.5, 0.1), 0.42, "iron", 20)
	kit.rod(Vector3(-1.1, deck + 0.5, 0.1), Vector3(-1.2, deck + 0.5, 0.1), 0.5, "iron", 24)
	kit.rod(Vector3(-0.45, deck + 1.25, -0.15), Vector3(0.55, deck + 1.25, -0.15), 0.24, "plate", 18)
	kit.rod(Vector3(0.1, deck + 1.47, -0.15), Vector3(0.1, deck + 1.54, -0.15), 0.06, "brass", 10)
	kit.rod(Vector3(-0.9, deck + 0.8, -0.3), Vector3(-0.95, deck + 1.7, -0.45), 0.065, "iron", 10)
	kit.rod(Vector3(-0.95, deck + 1.65, -0.45), Vector3(-0.8, deck + 1.85, -0.45), 0.065, "iron", 10, 0.075)
	kit.box(Vector3(0.5, 0.4, 0.16), Transform3D(Basis.IDENTITY, Vector3(0.75, deck + 1.05, 0.35)), "timber")
	for x: float in [0.62, 0.86]:
		kit.rod(Vector3(x, deck + 1.08, 0.43), Vector3(x, deck + 1.08, 0.46), 0.085, "brass", 14)
	# The roll of tools beside, and the board for whoever works underneath.
	kit.box(Vector3(0.95, 0.05, 1.9), Transform3D(Basis.IDENTITY, Vector3(0.0, _drop("generator", 0.0, 1.4) + 0.06, 1.0)), "plank")
	kit.box(Vector3(0.9, 0.03, 0.55), Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.75, _drop("generator", 1.75, 1.7) + 0.05, 1.7)), "canvas")
	for k in 4:
		kit.rod(Vector3(1.5 + k * 0.15, _drop("generator", 1.75, 1.7) + 0.09, 1.55), Vector3(1.6 + k * 0.17, _drop("generator", 1.75, 1.7) + 0.09, 1.85 + 0.04 * (k % 2)), 0.024, "worn", 6)
	_hold(kit, "generator", {"smoke": Vector3(-0.8, deck + 1.9, -0.45)})


# A stove under the open sky beside the road, and a bench. Drawn like the crew at 1.6 times its model, in whose
# metres the points are.
func _stove() -> void:
	var kit := Kit.new()
	kit.solid_box(Vector3(0.90, 1.0, 0.74), Transform3D(Basis.IDENTITY, Vector3(-0.78, 0.5, 0.0)))
	kit.solid_box(Vector3(1.5, 0.94, 0.74), Transform3D(Basis.IDENTITY, Vector3(0.44, 0.47, 0.0)))
	# Split wood, thrown down beside it.
	for log: Array in [[-1.62, 0.07, 0.05, 0.1, 0.07], [-1.46, 0.06, 0.02, -0.2, 0.06], [-1.77, 0.06, -0.04, 0.35, 0.06], [-1.55, 0.18, 0.0, 0.5, 0.06],
			[-1.69, 0.17, 0.06, -0.12, 0.065], [-1.36, 0.05, 0.36, 1.1, 0.055]]:
		var way := Vector3(sin(log[3]), 0.0, cos(log[3])) * 0.26
		var mid := Vector3(log[0], log[1] + _drop("stove", log[0], log[2], STOVE_SIZE), log[2])
		kit.rod(mid - way, mid + way, log[4], "timber", 7)
		for end: float in [-1.0, 1.0]:
			kit.rod(mid + way * end, mid + way * end * 1.012, log[4] * 0.86, "new_plank", 7)
	_clock_post(kit)
	var holder := _hold(kit, "stove", {"door": Vector3(-0.78, 0.58, 0.3), "pipe": Vector3(-0.60, 1.77, -0.22), "tins": Vector3(0.63, 1.07, -0.09)}, STOVE_SIZE)
	var made := _model(STOVE, holder, Transform3D(Basis.from_scale(Vector3.ONE * STOVE_SIZE), Vector3.ZERO))
	stove_door = made.find_child("Door", true, false)
	# The bench is looked at from an arm's length: its boards wear a finer cut of the same wood.
	for view: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
		for k in view.mesh.get_surface_count():
			if view.get_surface_override_material(k) == Kit.material("new_plank"):
				view.set_surface_override_material(k, Kit.material("bench_plank"))
	# Loaf, string, pencil and the rest are small: from further off nobody can tell them apart.
	for view: MeshInstance3D in _model(STOVE_THINGS, made, Transform3D.IDENTITY).find_children("*", "MeshInstance3D", true, false):
		view.visibility_range_end = 45.0
		view.visibility_range_end_margin = 3.0
	# Two tins on the bench.
	for tin: Array in [["tin_a", TINS[0], 78.0], ["tin_b", TINS[1], 97.0]]:
		tins.append(_model(tin[1], made, Transform3D(Basis(Vector3.UP, deg_to_rad(tin[2])), made.find_child(tin[0], true, false).position)))
	cup = _model(CUP, made, Transform3D(Basis(Vector3.UP, -0.5), CUP_AT))
	var tea := ShaderMaterial.new()
	tea.shader = load("res://assets/park/camp/camp_tea.gdshader")
	var level := cup.find_child("tea", true, false) as MeshInstance3D
	level.material_override = tea
	level.position.y += TEA_UP
	clock = _model(CLOCK, made, Transform3D(Basis(Vector3.UP, -0.10), CLOCK_AT))
	for view: MeshInstance3D in clock.find_children("*", "MeshInstance3D", true, false):
		for k in view.mesh.get_surface_count():
			var wood: String = {"oak_wood": "oak", "oak_dark": "oak_dark"}.get(view.mesh.surface_get_material(k).resource_name, "")
			if wood != "":
				view.set_surface_override_material(k, Kit.material(wood))
	card = MeshInstance3D.new()
	card.name = "Card"
	card.mesh = QuadMesh.new()
	card.mesh.size = CARD_SIZE
	card.position = CARD_AT
	var paper := ShaderMaterial.new()
	paper.shader = load("res://assets/park/camp/camp_card.gdshader")
	paper.set_shader_parameter("paper", load(CARD))
	paper.set_shader_parameter("card_m", CARD_SIZE)
	paper.set_shader_parameter("holes", 0)
	card.material_override = paper
	clock.add_child(card)
	for view: GeometryInstance3D in cup.find_children("*", "MeshInstance3D", true, false) + [card]:
		view.visibility_range_end = 45.0
		view.visibility_range_end_margin = 3.0
	_smoke(holder, Vector3(-0.60, 1.74, -0.22) * STOVE_SIZE, Vector2(1.7, 3.4))
	_smoke(holder, (CUP_AT + Vector3.UP * 0.095) * STOVE_SIZE, Vector2(0.20, 0.44), Color(0.86, 0.78, 0.72), 0.34, 0.07, 2.4)
	# Camp has its six lamps. What the fire throws past the door lies on the ground as a glow, and never on the stove's own iron.
	for row: Array in [["Glow", Vector3(3.4, 1.6, 3.2), Vector3(-0.62, 0.0, 1.1), ground.LAND_LAYER], ["Firebox", Vector3(0.74, 0.50, 0.62), Vector3(-0.78, 0.55, 0.02), 1]]:
		var glow := Decal.new()
		glow.name = row[0]
		glow.size = row[1] * STOVE_SIZE
		glow.position = row[2] * STOVE_SIZE
		glow.cull_mask = row[3]
		glow.texture_emission = _pool()
		glow.modulate = Color("ff7a2c")
		glow.albedo_mix = 0.0
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = 60.0
		glow.distance_fade_length = 20.0
		holder.add_child(glow)
		stove_glows.append(glow)


# What the clock hangs on at the end of the bench: a post, a shelf under it, a lid of tin against the rain and a lantern.
func _clock_post(kit: Kit) -> void:
	var x := CLOCK_AT.x
	var z := CLOCK_AT.z - 0.20
	var foot := _drop("stove", x, z, STOVE_SIZE)
	kit.box(Vector3(0.15, 2.12 - foot, 0.13), Transform3D(Basis(Vector3.BACK, 0.012), Vector3(x, (2.02 + foot) * 0.5, z)), "timber_v")
	kit.box(Vector3(0.62, 0.035, 0.36), Transform3D(Basis(Vector3.UP, -0.10), Vector3(x, CLOCK_AT.y - 0.018, CLOCK_AT.z + 0.01)), "plank")
	for side: float in [-0.20, 0.20]:
		kit.bar(Vector3(x + side * 0.3, CLOCK_AT.y - 0.34, z + 0.05), Vector3(x + side, CLOCK_AT.y - 0.04, CLOCK_AT.z + 0.13), 0.035, 0.05, "timber")
	var rows := []
	for j in 2:
		var line := []
		for i in 15:
			line.append(Vector3(x - 0.52 + i * 0.075, 2.10 - 0.14 * j + 0.012 * (i % 2) - 0.02 * i / 14.0, z - 0.16 + 0.66 * j))
		rows.append(line)
	kit.sheet(rows, "plate")
	kit.bar(Vector3(x - 0.46, 2.03, z + 0.06), Vector3(x + 0.46, 2.01, z + 0.06), 0.05, 0.06, "timber")
	for side: float in [-1.0, 1.0]:
		kit.bar(Vector3(x, 1.80, z + 0.06), Vector3(x + side * 0.36, 2.0, z + 0.06), 0.04, 0.045, "timber")
	var hook := Vector3(x - 0.42, 1.99, z + 0.12)
	kit.rod(hook, hook - Vector3.UP * 0.12, 0.007, "iron", 5)
	kit.rod(hook - Vector3.UP * 0.12, hook - Vector3.UP * 0.17, 0.03, "iron", 12, 0.075)
	kit.rod(hook - Vector3.UP * 0.17, hook - Vector3.UP * 0.31, 0.042, "bulb", 12, 0.05)
	kit.rod(hook - Vector3.UP * 0.31, hook - Vector3.UP * 0.36, 0.075, "iron", 12)
	for k in 4:
		var side := Vector3(cos(k * PI * 0.5 + 0.4), 0.0, sin(k * PI * 0.5 + 0.4)) * 0.066
		kit.rod(hook + side - Vector3.UP * 0.16, hook + side - Vector3.UP * 0.32, 0.006, "iron", 5)
	kit.solid_box(Vector3(0.62, 2.1, 0.42), Transform3D(Basis.IDENTITY, Vector3(x, 1.05, CLOCK_AT.z - 0.05)))


# A round pool of light, brightest a little before the middle.
static func _pool() -> GradientTexture2D:
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	fall.colors = PackedColorArray([Color.WHITE, Color(0.55, 0.55, 0.55), Color(0.13, 0.13, 0.13), Color.BLACK])
	var out := GradientTexture2D.new()
	out.gradient = fall
	out.fill = GradientTexture2D.FILL_RADIAL
	out.fill_from = Vector2(0.5, 0.36)
	out.fill_to = Vector2(0.5, 0.95)
	out.width = 128
	out.height = 128
	return out


# A modeller's part: its slots named camp_* wear Camp's own materials, and its solid stays out.
func _model(path: String, under: Node3D, at: Transform3D) -> Node3D:
	var made: Node3D = (load(path) as PackedScene).instantiate()
	made.transform = at
	under.add_child(made)
	for solid: StaticBody3D in made.find_children("*", "StaticBody3D", true, false):
		solid.free()
	for view: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
		for k in view.mesh.get_surface_count():
			var slot := view.mesh.surface_get_material(k)
			var key := slot.resource_name.trim_prefix("camp_") if slot != null and slot.resource_name.begins_with("camp_") else ""
			if Kit.MATERIALS.has(key) or Kit.GLOW.has(key):
				view.set_surface_override_material(k, Kit.material(key))
	return made


# A slab of the old dam, tipped on its own rubble: the jump from the road back into the yard.
func _slab() -> void:
	var kit := Kit.new()
	var rows := []
	var foot := _drop("slab", 0.0, -5.4)
	for k in 13:
		var z := -5.4 + k * 0.8
		var t := k / 12.0
		var y := maxf(foot + 2.7 * pow(t, 1.45), maxf(_drop("slab", -2.6, z), _drop("slab", 2.6, z)) + 0.03) if k > 0 else foot - 0.12
		rows.append([Vector3(-2.9 + 0.35 * sin(k * 1.9), y, z), Vector3(0.0, y + 0.02, z), Vector3(2.9 + 0.3 * sin(k * 2.7 + 1.0), y, z)])
	kit.ramp(rows, "concrete")
	var edge: Vector3 = rows[-1][1]
	kit.box(Vector3(5.5, 0.62, 0.5), Transform3D(Basis(Vector3.RIGHT, -0.36), edge + Vector3(0.0, -0.36, -0.3)), "concrete")
	var rods := Kit.new()
	for k in 6:
		var at := Vector3(-2.3 + k * 0.92 + 0.1 * sin(k * 5.0), 0.0, 0.0)
		rods.rod(at, at + Vector3(0.12 * sin(k * 2.0), 0.02 - 0.12 * (k % 3), 0.35 + 0.2 * (k % 2)), 0.028, "iron", 6)
	for k in 9:
		var x := -2.5 + (k % 3) * 2.5
		var z := 3.4 - (k / 3) * 2.0
		var low := _drop("slab", x, z)
		var high := foot + 2.7 * pow((z + 5.4) / 9.6, 1.45) - 0.2
		if high - low > 0.35:
			kit.box(Vector3(1.6, high - low + 0.5, 1.5), Transform3D(Basis(Vector3.UP, 0.4 * sin(k * 3.3)), Vector3(x, (high + low) * 0.5 - 0.25, z)), "concrete", true)
	_part(rods, _hold(kit, "slab", {"lip": edge}), "Rods", Transform3D(Basis.IDENTITY, edge + Vector3(0.0, -0.28, -0.05)))


# A flat wagon that somebody winched across the wash: the way over, and a jump for a ball that takes it at speed.
func _flatcar() -> void:
	var kit := Kit.new()
	const LONG := 17.0
	const WIDE := 4.4
	var near := _drop("flatcar", -LONG * 0.5, 0.0)
	var over := _drop("flatcar", LONG * 0.5, 0.0)
	var from := Vector3(-LONG * 0.5, near + 0.42, 0.0)
	var to := Vector3(LONG * 0.5, over + 0.42, 0.0)
	# Tipped a little to one side, as it settled.
	var along := (to - from).normalized()
	var up := (Vector3.UP + Vector3(0.0, 0.0, 0.045)).slide(along).normalized()
	var lie := Transform3D(Basis(along, up, along.cross(up)), (from + to) * 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	# Boards across, a few gone, a few lifted.
	var count := int(LONG / 0.44)
	for k in count:
		if k in [11, 12, 27]:
			continue
		var x := -LONG * 0.5 + (k + 0.5) * LONG / count
		var turn := Basis(Vector3.UP, rng.randfn(0.0, 0.008)) * Basis(Vector3.RIGHT, rng.randfn(0.0, 0.004))
		kit.box(Vector3(0.41, 0.09, WIDE + rng.randf_range(-0.16, 0.10)), lie * Transform3D(turn, Vector3(x, rng.randf_range(-0.012, 0.012), 0.0)), "plank")
	# Sills, fish-bellied in the middle, and the headstocks with their buffers.
	for z: float in [-WIDE * 0.46, -0.75, 0.75, WIDE * 0.46]:
		kit.box(Vector3(LONG, 0.36, 0.16), lie * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.23, z)), "iron")
	for z: float in [-0.75, 0.75]:
		kit.box(Vector3(LONG * 0.42, 0.34, 0.12), lie * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.55, z)), "iron")
		for side: float in [-1.0, 1.0]:
			kit.bar(lie * Vector3(side * LONG * 0.21, -0.64, z), lie * Vector3(side * LONG * 0.33, -0.38, z), 0.11, 0.14, "iron")
	for k in 6:
		kit.box(Vector3(0.14, 0.26, WIDE * 0.94), lie * Transform3D(Basis.IDENTITY, Vector3(-LONG * 0.4 + k * LONG * 0.16, -0.24, 0.0)), "iron")
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.24, 0.5, WIDE + 0.1), lie * Transform3D(Basis.IDENTITY, Vector3(side * (LONG * 0.5 - 0.14), -0.32, 0.0)), "plate")
	# Stake pockets along the sides; two still hold their stakes.
	for k in 7:
		for side: float in [-1.0, 1.0]:
			var x := -LONG * 0.42 + k * LONG * 0.14
			kit.box(Vector3(0.24, 0.24, 0.12), lie * Transform3D(Basis.IDENTITY, Vector3(x, -0.18, side * (WIDE * 0.5 + 0.04))), "worn")
			if (k == 1 and side > 0.0) or (k == 5 and side < 0.0):
				kit.box(Vector3(0.12, 1.5, 0.1), lie * Transform3D(Basis(Vector3.BACK, 0.09 * side), Vector3(x, 0.55, side * (WIDE * 0.5 + 0.04))), "timber")
	# One truck still hangs under it, the other rolled down into the wash.
	_truck(kit, lie * Transform3D(Basis.IDENTITY, Vector3(LONG * 0.26, -0.95, 0.0)))
	var down := Vector3(-1.6, _drop("flatcar", -1.6, 5.4) + 0.38, 5.4)
	_truck(kit, Transform3D(Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, 0.32), down))
	# The bank is packed up to the boards at both ends.
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var x := side * (LONG * 0.5 + 0.35 + k * 0.42)
			var foot := _drop("flatcar", x, 0.0)
			var top := lerpf((from if side < 0.0 else to).y, foot + 0.06, (k + 1) / 5.5)
			kit.box(Vector3(0.36, 0.2, WIDE - 0.3 + 0.2 * sin(k * 2.3)), Transform3D(Basis(Vector3.UP, 0.05 * sin(k * 4.1)) * Basis(Vector3.BACK, -side * 0.16), Vector3(x, top - 0.10, 0.06 * sin(k * 3.0))), "timber")
		var low := Vector3(side * (LONG * 0.5 + 2.7), _drop("flatcar", side * (LONG * 0.5 + 2.7), 0.0) - 0.12, 0.0)
		var high := from if side < 0.0 else to
		kit.solid_bar(low - Vector3.UP * 0.1, high - Vector3.UP * 0.07, WIDE - 0.2, 0.24)
	kit.solid_box(Vector3(LONG, 0.4, WIDE), lie * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.155, 0.0)))
	_hold(kit, "flatcar", {"deck": lie * Vector3.ZERO})


func _truck(kit: Kit, at: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(2.5, 0.26, 0.14), at * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, side * 0.98)), "iron")
		kit.rod(at * Vector3(side * 0.85, -0.06, -1.12), at * Vector3(side * 0.85, -0.06, 1.12), 0.08, "worn", 10)
		for z: float in [-0.74, 0.74]:
			kit.rod(at * Vector3(side * 0.85, -0.06, z - 0.05), at * Vector3(side * 0.85, -0.06, z + 0.05), 0.42, "iron", 20)
			kit.rod(at * Vector3(side * 0.85, -0.06, z * 0.93 - 0.025), at * Vector3(side * 0.85, -0.06, z * 0.93 + 0.025), 0.48, "worn", 20)
	kit.box(Vector3(0.42, 0.3, 2.0), at, "plate")


# Moss's music: a chest of planks with a brass horn and a dial that is always warm.
func _music() -> void:
	var kit := Kit.new()
	kit.box(Vector3(1.7, 1.25, 0.95), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.92, 0.0)), "plank", true)
	kit.box(Vector3(1.86, 0.1, 1.08), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0)), "timber")
	kit.box(Vector3(1.78, 0.1, 1.0), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.3, 0.0)), "timber")
	for x: float in [-0.72, 0.72]:
		for z: float in [-0.36, 0.36]:
			kit.rod(Vector3(x, -0.1, z), Vector3(x, 0.3, z), 0.06, "iron", 8)
	kit.box(Vector3(0.62, 0.2, 0.03), Transform3D(Basis.IDENTITY, Vector3(-0.42, 1.32, 0.49)), "window")
	kit.box(Vector3(0.74, 0.32, 0.02), Transform3D(Basis.IDENTITY, Vector3(-0.42, 1.32, 0.478)), "brass")
	for x: float in [0.22, 0.44, 0.66]:
		kit.rod(Vector3(x, 1.32, 0.46), Vector3(x, 1.32, 0.56), 0.065, "brass", 14)
	for k in 9:
		kit.box(Vector3(0.05, 0.62, 0.04), Transform3D(Basis.IDENTITY, Vector3(-0.64 + k * 0.16, 0.76, 0.49)), "brass")
	kit.box(Vector3(1.4, 0.62, 0.02), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.76, 0.475)), "iron")
	kit.rod(Vector3(0.35, 1.65, -0.1), Vector3(0.35, 1.7, -0.1), 0.42, "worn", 26)
	var record := Kit.new()
	record.rod(Vector3.ZERO, Vector3(0.0, 0.03, 0.0), 0.38, "iron", 26)
	var horn := Kit.new()
	var foot := Vector3(-0.5, 1.62, -0.25)
	var last := Vector3.ZERO
	var width := 0.045
	for k in range(1, 12):
		var t := k / 11.0
		var at := Vector3(0.12 * sin(t * PI), sin(t * 2.0), 0.85 * t * t)
		var next := 0.045 + 0.46 * pow(t, 3.2)
		horn.rod(last, at, width, "brass", 18, next, false, false)
		horn.rod(at, last, next * 0.985, "brass", 18, width * 0.97, false, false)
		last = at
		width = next
	var holder := _hold(kit, "music")
	_part(record, holder, "Record", Transform3D(Basis.IDENTITY, Vector3(0.35, 1.7, -0.1)))
	_part(horn, holder, "Horn", Transform3D(Basis.IDENTITY, foot))


# A field radio on two crates, its wire run up a pole.
func _radio() -> void:
	var kit := Kit.new()
	var low := _drop("radio", 0.0, 0.0)
	kit.box(Vector3(1.5, 0.6, 0.9), Transform3D(Basis.IDENTITY, Vector3(0.0, low + 0.28, 0.0)), "timber", true)
	kit.box(Vector3(1.25, 0.5, 0.8), Transform3D(Basis(Vector3.UP, 0.12), Vector3(-0.06, low + 0.83, 0.0)), "timber", true)
	for y: float in [0.12, 0.44]:
		kit.box(Vector3(1.54, 0.2, 0.04), Transform3D(Basis.IDENTITY, Vector3(0.0, low + y, 0.46)), "plank")
	var top := low + 1.08
	kit.box(Vector3(1.05, 0.7, 0.5), Transform3D(Basis.IDENTITY, Vector3(-0.05, top + 0.35, 0.0)), "plate")
	kit.box(Vector3(0.97, 0.62, 0.03), Transform3D(Basis.IDENTITY, Vector3(-0.05, top + 0.35, 0.255)), "iron")
	kit.box(Vector3(0.34, 0.14, 0.02), Transform3D(Basis.IDENTITY, Vector3(-0.29, top + 0.5, 0.275)), "window")
	for k in 6:
		kit.box(Vector3(0.36, 0.025, 0.02), Transform3D(Basis.IDENTITY, Vector3(0.2, top + 0.17 + k * 0.07, 0.28)), "worn")
	for x: float in [-0.4, -0.18]:
		kit.rod(Vector3(x, top + 0.2, 0.26), Vector3(x, top + 0.2, 0.34), 0.07, "brass", 14)
	kit.arc(Vector3(-0.05, top + 0.68, 0.0), Vector3.RIGHT, Vector3.UP, 0.26, 10.0, 170.0, 0.05, 0.03, "leather")
	var pole := Vector3(0.95, low - 0.3, -0.35)
	kit.rod(pole, pole + Vector3(0.05, 6.4, 0.0), 0.055, "iron", 10, 0.035)
	for y: float in [4.6, 5.2, 5.7]:
		kit.rod(pole + Vector3(-0.7 + (y - 4.6) * 0.3, y, 0.0), pole + Vector3(0.8 - (y - 4.6) * 0.3, y, 0.0), 0.018, "worn", 6)
	_cable(kit, Vector3(0.4, top + 0.6, -0.2), pole + Vector3(0.05, 5.7, 0.0), 0.35, 0.014)
	_hold(kit, "radio", {"interact": Vector3(0.0, 1.0, 0.9)})


# Moss's shelves: a cup for every deed. What is not won yet has its place, and dust on it.
func _trophies() -> void:
	const WIDE := 4.2
	const ROWS := 4
	const EACH := 7
	var kit := Kit.new()
	for x: float in [-WIDE * 0.5, WIDE * 0.5]:
		for z: float in [-0.28, 0.28]:
			var low := _drop("trophies", x, z)
			kit.bar(Vector3(x, low - 0.2, z), Vector3(x * 0.98, 3.1, z), 0.13, 0.13, "timber", true)
	for row in ROWS:
		kit.box(Vector3(WIDE + 0.25, 0.07, 0.68), Transform3D(Basis(Vector3.BACK, 0.006 * (row - 1.5)), Vector3(0.0, 0.62 + row * 0.68, 0.0)), "plank")
	for k in 9:
		kit.box(Vector3(0.44, 2.5, 0.04), Transform3D(Basis.IDENTITY, Vector3(-1.88 + k * 0.47, 1.75 + 0.03 * sin(k * 2.0), -0.35)), "timber")
	kit.solid_box(Vector3(WIDE + 0.2, 3.0, 0.7), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.5, 0.0)))
	for x: float in [-1.5, 1.5]:
		kit.bar(Vector3(x, 3.05, -0.36), Vector3(x, 3.32, 0.62), 0.09, 0.09, "timber")
	kit.sheet([[Vector3(-2.5, 3.1, -0.6), Vector3(2.5, 3.1, -0.6)], [Vector3(-2.5, 3.36, 0.75), Vector3(2.5, 3.36, 0.75)]], "plate")
	var holder := _hold(kit, "trophies", {"interact": Vector3(0.0, 1.0, 1.2)})
	for k in ROWS * EACH:
		var cup := Kit.new()
		var of := "brass" if k % 3 != 1 else "worn"
		match k % 4:
			0:
				cup.rod(Vector3.ZERO, Vector3.UP * 0.05, 0.12, "timber", 14)
				cup.rod(Vector3.UP * 0.05, Vector3.UP * 0.17, 0.035, of, 10)
				cup.rod(Vector3.UP * 0.17, Vector3.UP * 0.4, 0.07, of, 18, 0.15)
				for side: float in [-1.0, 1.0]:
					cup.arc(Vector3(side * 0.13, 0.3, 0.0), Vector3.RIGHT * side, Vector3.UP, 0.07, -90.0, 90.0, 0.03, 0.02, of, false, 7)
			1:
				cup.rod(Vector3(0.0, 0.17, -0.03), Vector3(0.0, 0.17, 0.03), 0.17, of, 22)
				cup.rod(Vector3(0.0, 0.17, 0.03), Vector3(0.0, 0.17, 0.05), 0.07, "iron", 16)
			2:
				cup.rod(Vector3.ZERO, Vector3.UP * 0.32, 0.075, of, 16)
				cup.rod(Vector3.UP * 0.32, Vector3.UP * 0.42, 0.075, of, 16, 0.02)
			3:
				cup.box(Vector3(0.3, 0.36, 0.05), Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.0, 0.18, 0.0)), "timber")
				cup.box(Vector3(0.2, 0.2, 0.03), Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.0, 0.19, 0.035)), of)
		trophies.append(cup.finish(holder, "Trophy%d" % k, Transform3D(Basis(Vector3.UP, 0.25 * sin(k * 4.0)),
			Vector3(-WIDE * 0.5 + (k % EACH + 0.6) * WIDE / EACH, 0.66 + (ROWS - 1 - k / EACH) * 0.68, 0.06 * sin(k * 3.0)))))


# The scrapbook lies open on a crate under a small lamp.
func _book() -> void:
	var kit := Kit.new()
	kit.box(Vector3(1.2, 0.95, 0.8), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0)), "timber", true)
	for y: float in [0.12, 0.42, 0.72]:
		kit.box(Vector3(1.26, 0.2, 0.05), Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.42)), "plank")
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.44, 0.07, 0.6), Transform3D(Basis(Vector3.BACK, side * 0.1), Vector3(side * 0.22, 0.95, 0.04)), "canvas")
	kit.box(Vector3(0.94, 0.03, 0.66), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.91, 0.04)), "iron")
	kit.rod(Vector3(-0.5, 0.9, -0.25), Vector3(-0.5, 1.05, -0.25), 0.09, "brass", 12, 0.05)
	kit.rod(Vector3(-0.5, 1.05, -0.25), Vector3(-0.5, 1.2, -0.25), 0.05, "bulb", 10, 0.035)
	_hold(kit, "book")


func _board() -> void:
	var kit := Kit.new()
	for x: float in [-1.9, 1.9]:
		kit.bar(Vector3(x, _drop("board", x, 0.0) - 0.4, 0.0), Vector3(x * 0.96, 4.5, 0.0), 0.2, 0.26, "iron", true, Vector3.BACK)
	kit.box(Vector3(4.4, 0.2, 0.24), Transform3D(Basis.IDENTITY, Vector3(0.0, 4.35, 0.0)), "iron")
	kit.box(Vector3(3.3, 2.6, 0.12), Transform3D(Basis(Vector3.BACK, 0.012), Vector3(0.0, 2.55, 0.08)), "plate", true)
	var papers := Kit.new()
	var pinned := Vector3(0.0, 3.55, 0.17)
	for k in 6:
		var at := Vector3(-1.05 + (k % 3) * 1.05 + 0.08 * sin(k * 2.2), 3.1 - floorf(k / 3.0) * 1.15, 0.17)
		papers.box(Vector3(0.62, 0.84, 0.015), Transform3D(Basis(Vector3.BACK, 0.07 * sin(k * 3.7)), at - pinned), "canvas")
	_part(papers, _hold(kit, "board", {"interact": Vector3(0.0, 1.0, 2.0)}), "Papers", Transform3D(Basis.IDENTITY, pinned))


func _pen() -> void:
	var kit := Kit.new()
	# A mine cart turned over, with a door cut into its side.
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(1.4, 1.7, 0.09), Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(x * 1.5, 0.85, 1.5)), "plate", true)
	kit.box(Vector3(4.4, 0.8, 0.09), Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0.0, 2.05, 1.36)), "plate")
	kit.box(Vector3(4.4, 2.5, 0.09), Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 1.2, -1.5)), "plate", true)
	for x: float in [-2.2, 2.2]:
		kit.box(Vector3(0.09, 2.45, 2.9), Transform3D(Basis(Vector3.BACK, 0.1 * signf(x)), Vector3(x, 1.2, 0.0)), "plate", true)
	kit.box(Vector3(4.1, 0.1, 2.7), Transform3D(Basis.IDENTITY, Vector3(0.0, 2.45, 0.0)), "plate")
	for x: float in [-1.2, 1.2]:
		kit.rod(Vector3(x, 2.85, -1.3), Vector3(x, 2.85, 1.3), 0.08, "iron")
		for z: float in [-1.0, 1.0]:
			kit.rod(Vector3(x, 2.85, z - 0.07), Vector3(x, 2.85, z + 0.07), 0.42, "iron", 18)
	# The companion's bench beside it stands by itself.
	var bench := Kit.new()
	var stands := Vector3(5.4, 0.0, 0.6)
	bench.box(Vector3(3.2, 0.12, 0.9), Transform3D(Basis(Vector3.UP, 0.1), Vector3(0.0, 1.35, 0.0)), "plank", true)
	for x: float in [-1.2, 1.1]:
		bench.box(Vector3(0.5, 1.3, 0.7), Transform3D(Basis.IDENTITY, Vector3(x, 0.62, 0.0)), "iron", true)
	var holder := _hold(kit, "pen", {"interact": Vector3(0.0, 1.0, 3.6), "pet_home": Vector3(-1.4, 0.0, 3.4), "bench": Vector3(5.4, 1.0, 2.8)})
	_part(bench, holder, "Bench", Transform3D(Basis.IDENTITY, stands))


# An old spillway chute that ends in a kicker, and beyond it three pipe rings in a frame.
func _lane() -> void:
	var kit := Kit.new()
	var low := func(z: float) -> float:
		return maxf(maxf(_drop("lane", -2.4, z), _drop("lane", 2.4, z)), _drop("lane", 0.0, z)) + 0.05
	var rows := []
	var top := 0.0
	for k in 15:
		var z := 14.0 - k
		top = maxf(top, low.call(z)) if k > 0 else _drop("lane", 0.0, z)
		rows.append([Vector3(-LANE_HALF, top, z), Vector3(0.0, top, z), Vector3(LANE_HALF, top, z)])
	for k in range(1, 15):
		var turn := deg_to_rad(LIP_DEG * k / 14.0)
		var at := Vector3(0.0, top + KICK_R * (1.0 - cos(turn)), -KICK_R * sin(turn))
		rows.append([at + Vector3.LEFT * LANE_HALF, at, at + Vector3.RIGHT * LANE_HALF])
	kit.ramp(rows, "concrete")
	var lip: Vector3 = rows[-1][1]
	# Side walls in lengths, two of them broken off, with a rail worn bright by balls.
	for side: float in [-1.0, 1.0]:
		for k in 27:
			var a: Vector3 = rows[k][2 if side > 0.0 else 0]
			var b: Vector3 = rows[k + 1][2 if side > 0.0 else 0]
			var high := 0.95 if not (side > 0.0 and k in [4, 5]) and not (side < 0.0 and k < 2) else 0.42
			var out := Vector3.RIGHT * side
			kit.bar(a + out * 0.2 + Vector3.UP * (high * 0.5 - 0.35), b + out * 0.2 + Vector3.UP * (high * 0.5 - 0.35), 0.4, high + 0.7, "concrete", true)
			if high > 0.5:
				kit.bar(a - out * 0.02 + Vector3.UP * 0.8, b - out * 0.02 + Vector3.UP * 0.8, 0.09, 0.14, "worn")
	# What holds the kicker up: two walls of old block and a timber under the lip.
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var z := lip.z * (0.42 + 0.13 * k)
			var high := top + KICK_R - sqrt(maxf(0.0, KICK_R * KICK_R - z * z))
			var foot := _drop("lane", side * 2.3, z) - 0.3
			kit.box(Vector3(0.6, high - foot, 0.66), Transform3D(Basis.IDENTITY, Vector3(side * 2.35, (high + foot) * 0.5 - 0.04, z)), "concrete", true)
	kit.box(Vector3(LANE_HALF * 2.0 + 0.8, 0.22, 0.26), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(LIP_DEG)), lip + Vector3(0.0, -0.14, 0.02)), "iron")
	var frame_z := lip.z - RINGS_M
	var release := lip + Vector3(0.0, 0.75, 0.0)
	for x: float in [-4.9, 4.9]:
		var foot := _drop("lane", x, frame_z)
		kit.box(Vector3(1.3, 0.9, 1.3), Transform3D(Basis(Vector3.UP, 0.1 * x), Vector3(x, foot + 0.2, frame_z)), "concrete", true)
		kit.box(Vector3(0.34, release.y + 7.0 - foot, 0.06), Transform3D(Basis.IDENTITY, Vector3(x, (release.y + 7.0 + foot) * 0.5, frame_z - 0.17)), "iron", true)
		kit.box(Vector3(0.34, release.y + 7.0 - foot, 0.06), Transform3D(Basis.IDENTITY, Vector3(x, (release.y + 7.0 + foot) * 0.5, frame_z + 0.17)), "iron")
		kit.box(Vector3(0.05, release.y + 7.0 - foot, 0.3), Transform3D(Basis.IDENTITY, Vector3(x, (release.y + 7.0 + foot) * 0.5, frame_z)), "iron")
	kit.box(Vector3(10.6, 0.4, 0.4), Transform3D(Basis(Vector3.BACK, 0.012), Vector3(0.0, release.y + 7.0, frame_z)), "iron", true)
	var points := {"lip": lip, "score": Vector3(0.0, release.y + 8.0, frame_z + 0.3), "mouth": rows[0][1]}
	for id: String in RINGS:
		var row: Array = RINGS[id]
		var at := release + Vector3(row[0], row[1], -RINGS_M)
		points[id] = at
		for k in 20:
			var a := TAU * k / 20.0
			var b := TAU * (k + 1) / 20.0
			var way := Vector3(cos((a + b) * 0.5), sin((a + b) * 0.5), 0.0)
			kit.box(Vector3(row[2] * TAU / 20.0 + 0.08, 0.13, 0.62), Transform3D(Basis(way.cross(Vector3.BACK).normalized(), way, Vector3.BACK).orthonormalized(), at + way * (row[2] + 0.065)), "plate", true)
		for z: float in [-0.31, 0.31]:
			kit.tube(at + Vector3(0, 0, z - 0.05), at + Vector3(0, 0, z + 0.05), row[2] + 0.2, row[2] + 0.02, "worn" if z > 0.0 else "iron", 32)
		# Hung from the beam, or shored from the ground.
		for side: float in [-0.7, 0.7]:
			var from := at + Vector3(row[2] * side, row[2] * 0.72 + 0.1, 0.0)
			if row[1] > 0.0:
				kit.rod(from, Vector3(from.x, release.y + 6.9, frame_z), 0.045, "iron", 6)
			else:
				var below := at + Vector3(row[2] * side, -row[2] * 0.72, 0.0)
				kit.bar(below, Vector3(below.x * 1.15, _drop("lane", below.x, frame_z) - 0.2, frame_z + 0.2), 0.22, 0.22, "timber")
	kit.box(Vector3(6.2, 1.5, 0.1), Transform3D(Basis(Vector3.BACK, -0.015), Vector3(0.0, release.y + 8.0, frame_z)), "plate")
	for x: float in [-2.4, 2.4]:
		kit.bar(Vector3(x, release.y + 7.0, frame_z), Vector3(x, release.y + 8.5, frame_z), 0.1, 0.1, "iron")
	_hold(kit, "lane", points)


func _bulb_string() -> void:
	var kit := Kit.new()
	var tree := Layout.OLD_TREE
	var stands := Transform3D(Basis(Vector3.UP, deg_to_rad(tree[3])).scaled(Vector3.ONE * float(tree[4])), Vector3(tree[1], ground.height(tree[1], tree[2]), tree[2]))
	for trunk: Array in Layout.TRUNKS:
		var foot: Vector3 = stands * (trunk[0] as Vector3)
		kit.solid_rod(foot, foot + Vector3.UP * float(trunk[2]), float(trunk[1]) * float(tree[4]))
	var tied: Vector3 = stands * Layout.BRANCH
	kit.rod(tied, tied + Vector3.UP * 0.3, 0.02, "iron", 6)
	var tops: Array[Vector3] = [tied]
	for row: Array in Layout.POLES:
		var foot := Vector3(row[0], ground.height(row[0], row[1]), row[1])
		var top := foot + Vector3(0.12 * sin(row[0]), row[2] + 0.2, 0.1 * cos(row[1]))
		kit.rod(foot + Vector3.DOWN * 0.3, top, 0.085, "iron", 10, 0.07, true)
		kit.rod(foot + Vector3.DOWN * 0.1, foot + Vector3.UP * 0.85, 0.42, "plate", 18, -1.0, true)
		tops.append(top - Vector3.UP * 0.2)
	for run: Array in Layout.BULB_RUNS:
		var from := tops[run[0]]
		var to := tops[run[1]]
		var sag := from.distance_to(to) * 0.085
		_cable(kit, from, to, sag, 0.02)
		var many := int(from.distance_to(to) / Layout.BULB_GAP_M)
		for k in range(1, many):
			var t := float(k) / many
			var at := from.lerp(to, t) - Vector3.UP * (4.0 * sag * t * (1.0 - t))
			kit.rod(at, at - Vector3.UP * 0.16, 0.05, "iron", 8)
			kit.rod(at - Vector3.UP * 0.14, at - Vector3.UP * 0.19, 0.04, "iron", 10, 0.1)
			kit.rod(at - Vector3.UP * 0.19, at - Vector3.UP * 0.31, 0.03, "bulb", 10, 0.055)
			bulbs.append(at - Vector3.UP * 0.25)
	kit.finish(root, "BulbString")


# Where somebody sits: at the table, or on a crate where their work is. `y` is the height of the seat.
func seat(class_id: String, index: int) -> Transform3D:
	if not Layout.AWAY.has(class_id):
		var table: Node3D = places["table"]
		# Everyone faces the table; a figure looks along its own -Z.
		return Layout.place(point("table", "seat_%d" % index), table.rotation.y + (PI if Layout.SEATS[index][1] < 0.0 else 0.0))
	var row: Dictionary = Layout.AWAY[class_id]
	var pose := Layout.pose(row.place)
	var at: Vector3 = pose * (row.at as Vector3)
	return Layout.place(Vector3(at.x, ground.height(at.x, at.z) + Layout.STOOL_M, at.z), pose.basis.get_euler().y + deg_to_rad(row.yaw))


func _stools() -> void:
	for id: String in Layout.AWAY:
		var kit := Kit.new()
		for k in 4:
			kit.box(Vector3(0.66, 0.15, 0.05), Transform3D(Basis(Vector3.UP, 0.5 * PI * (k % 2)), Vector3(0.3 * float(k == 1) - 0.3 * float(k == 3), -0.16, 0.3 * float(k == 0) - 0.3 * float(k == 2))), "plank")
			kit.box(Vector3(0.66, 0.15, 0.05), Transform3D(Basis(Vector3.UP, 0.5 * PI * (k % 2)), Vector3(0.3 * float(k == 1) - 0.3 * float(k == 3), -0.55, 0.3 * float(k == 0) - 0.3 * float(k == 2))), "plank")
		for x: float in [-0.27, 0.27]:
			for z: float in [-0.27, 0.27]:
				kit.box(Vector3(0.09, 0.95, 0.09), Transform3D(Basis.IDENTITY, Vector3(x, -0.5, z)), "timber")
		kit.box(Vector3(0.72, 0.06, 0.72), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.03, 0.0)), "plank", true)
		kit.finish(root, "Stool_" + id, seat(id, 0))


# A slack line in ten straight pieces.
static func _cable(kit: Kit, from: Vector3, to: Vector3, sag: float, radius: float) -> void:
	var last := from
	for k in range(1, 11):
		var t := k / 10.0
		var at := from.lerp(to, t) - Vector3.UP * (4.0 * sag * t * (1.0 - t))
		kit.rod(last, at, radius, "iron", 5)
		last = at
