extends Node3D
# The house under a roof of old window glass: its columns and ribs, two furnaces in the bank, what is kept on the shelves, and
# the roof panes as they are drawn, whole and while they let go. The rules are in heat_works.gd. Everything stands in the bank
# or over it: the floor is the ball's.

const GlassWare := preload("res://src/presentation/glass_ware.gd")
const KIT := preload("res://assets/models/kilns/glass_hall.glb")
const PANE := preload("res://assets/shaders/old_pane.gdshader")

const FIRELIGHT := Color(1.0, 0.52, 0.16)
const LAMPLIGHT := Color(1.0, 0.90, 0.70)
# What comes down through the panes, so that one sees the floor. [colour, energy, range, over the floor]
const MOONFALL := [Color(0.46, 0.62, 1.0), 26.0, 58.0, 18.0]
# The model of the glazing bars is made for a pane of this size.
const BARS_FOR := Vector2(78.0, 22.8)
# A roof is this wide at least. Anything smaller is a pane on its own, without a house.
const ROOF_M := 60.0
const SKIN_BITS := Vector2i(60, 18)
# The glass is drawn so far under the face a ball rolls on.
const SKIN_UNDER_M := 0.02
const BRACKET_X := 32.4
# The bank begins here, and a shelf stands no higher in it than this over the floor.
const BANK_FROM_M := 31.4
const SHELF_HIGH_M := 3.0
const SHELVES := ["ShelfCrates", "ShelfWare", "ShelfPipes"]
# Beside the middle of the roof panes, along the house, as [side, along]. One furnace each side, never two abreast.
const FURNACES := [[-1.0, 0], [1.0, 1]]
const FURNACE_FRONT_M := 31.7
const SILL_M := 0.55
# Seen from the far end of the house these two show the way out.
const LAMP_BIG := 1.9
const SEEN_M := 260.0
const SMALL_SEEN_M := 130.0
const GOING_S := 0.75

# The room that everything in the house takes, by the names of its pieces, in world metres.
var stands: Dictionary[String, Array] = {}
var _panes: Array[Dictionary] = []
var _lights := []


static func is_pane(r: Dictionary) -> bool:
	var row: Dictionary = r.row
	return r.kind == "melt" and row.get("form", "") == "glass"


static func is_bench(r: Dictionary) -> bool:
	return r.kind == "gate" and String(r.id).ends_with("_bench")


static func bench(r: Dictionary) -> Node3D:
	var out := MeshInstance3D.new()
	out.mesh = GlassWare.parts(KIT)["Bench"]
	out.transform = r.frame
	return out


# A pane with its bars. They hang under the glass and go with it.
static func pane(r: Dictionary) -> Node3D:
	var out := _sheet(r)
	out.transform = r.frame
	if r.size.x >= ROOF_M:
		var bars := MeshInstance3D.new()
		bars.name = "Bars"
		bars.mesh = GlassWare.parts(KIT)["Bars"]
		bars.scale = Vector3(r.size.x / BARS_FOR.x, 1.0, r.size.z / BARS_FOR.y)
		out.add_child(bars)
	return out


static func _sheet(r: Dictionary) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var skin := PlaneMesh.new()
	skin.size = Vector2(r.size.x, r.size.z)
	skin.subdivide_width = SKIN_BITS.x
	skin.subdivide_depth = SKIN_BITS.y
	skin.center_offset.y = r.size.y * 0.5 - SKIN_UNDER_M
	out.mesh = skin
	# Moonlight goes through it. Only its bars throw a shadow.
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = PANE
	look.set_shader_parameter("half_m", skin.size * 0.5)
	out.material_override = look
	return out


func dress(rows: Array[Dictionary], ground: Callable) -> void:
	var roof: Array[Dictionary] = []
	for r in rows:
		if is_pane(r):
			var going := _sheet(r)
			going.visible = false
			add_child(going)
			going.transform = r.frame
			_panes.append({"r": r, "view": going, "t": -1.0, "open": r.open})
			if r.size.x >= ROOF_M:
				roof.append(r)
	if not roof.is_empty():
		_build(roof, ground)


# The house of these panes. They lie one behind the other along its length, and a rib runs under every joint.
func _build(roof: Array[Dictionary], ground: Callable) -> void:
	var kit := GlassWare.parts(KIT)
	var turn: Basis = roof[0].frame.basis
	var middle := Vector3.ZERO
	for r in roof:
		middle += r.frame.origin / roof.size()
	var under: float = middle.y - roof[0].size.y * 0.5
	var floor_y: float = ground.call(middle.x, middle.z) if ground.is_valid() else under - 23.9
	var along: Array = roof.map(func(r: Dictionary) -> float: return (turn.inverse() * (r.frame.origin - middle)).z)
	along.sort()
	var half: float = roof[0].size.z * 0.5
	var place := func(side: float, z: float, y: float, yaw: float) -> Transform3D:
		return Transform3D(turn * Basis(Vector3.UP, yaw), Vector3(middle.x, y, middle.z) + turn * Vector3(side, 0.0, z))
	var columns: Array[Transform3D] = []
	var ribs: Array[Transform3D] = []
	var joints: Array = [along[0] - half] + along.slice(0, -1).map(func(z: float) -> float: return z + half)
	for z: float in joints:
		for side: float in [-1.0, 1.0]:
			columns.append(place.call(side * BRACKET_X, z, floor_y, 0.0))
			ribs.append(place.call(0.0, z, under, 0.0 if side > 0.0 else PI))
	for part: Array in [["Column", columns], ["Rib", ribs]]:
		_stand(kit, part[0], part[1], SEEN_M)
	var furnaces: Array[Transform3D] = []
	for f: Array in FURNACES:
		var at: Transform3D = place.call(f[0] * FURNACE_FRONT_M, along[int(f[1]) + 1], floor_y, -f[0] * PI * 0.5)
		if ground.is_valid():
			# Its sill lies just over the bank.
			at.origin.y = maxf(floor_y, float(ground.call(at.origin.x, at.origin.z)) - SILL_M)
		furnaces.append(at)
		_lights.append([at * Vector3(0.0, 2.6, 3.2), FIRELIGHT, 4.5, 26.0])
	_stand(kit, "Furnace", furnaces, SEEN_M)
	var lamps: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var at: Transform3D = place.call(side * (BRACKET_X - 0.4), joints[0], floor_y + 9.0, -side * PI * 0.5)
		at = at.scaled_local(Vector3.ONE * LAMP_BIG)
		lamps.append(at)
		_lights.append([at * Vector3(0.0, -0.4, 1.4), LAMPLIGHT, 4.0, 26.0])
	_stand(kit, "Lantern", lamps, SEEN_M)
	for z: float in [along[0] + half, along[-1] - half]:
		var from: Transform3D = place.call(0.0, z, floor_y + MOONFALL[3], 0.0)
		_lights.append([from.origin, MOONFALL[0], MOONFALL[1], MOONFALL[2]])
	if ground.is_valid():
		_shelve(kit, along, floor_y, place, ground)


# Two shelves to a bay each side, as low in the bank as it lets them, and none where a furnace stands.
func _shelve(kit: Dictionary, along: Array, floor_y: float, place: Callable, ground: Callable) -> void:
	var at := {}
	var n := 0
	for side: float in [-1.0, 1.0]:
		for i in along.size():
			if FURNACES.any(func(f: Array) -> bool: return f[0] == side and int(f[1]) + 1 == i):
				continue
			for beside: float in [-5.0, 5.0]:
				var kind: String = SHELVES[n % SHELVES.size()]
				n += 1
				# Into the bank until its top lies level with the ground.
				var x := BANK_FROM_M
				var y := floor_y
				while x < BANK_FROM_M + 4.0:
					var foot: Transform3D = place.call(side * x, along[i] + beside, 0.0, 0.0)
					y = ground.call(foot.origin.x, foot.origin.z)
					if y > floor_y + 1.2:
						break
					x += 0.1
				if not at.has(kind):
					var none: Array[Transform3D] = []
					at[kind] = none
				var there: Array[Transform3D] = at[kind]
				there.append(place.call(side * x, along[i] + beside, minf(y, floor_y + SHELF_HIGH_M) + 0.5, -side * PI * 0.5))
	for kind: String in at:
		_stand(kit, kind, at[kind], SMALL_SEEN_M)


func _stand(kit: Dictionary, piece: String, at: Array[Transform3D], seen_m: float) -> void:
	var _crowd := GlassWare.many(self, kit[piece], at, seen_m)
	var mesh: Mesh = kit[piece]
	stands[piece] = at.map(func(xf: Transform3D) -> AABB: return xf * mesh.get_aabb())


# What gives light, as heat_view.gd shares it out: [place, colour, energy, range].
func lights() -> Array:
	return _lights


# `at` is the ball. The glass lets go round it first.
func show_now(delta: float, at: Vector3) -> void:
	for p in _panes:
		var view: MeshInstance3D = p.view
		if p.open != p.r.open:
			p.open = p.r.open
			p.t = 0.0 if p.open else -1.0
			view.visible = p.open
			var frame: Transform3D = p.r.frame
			var from := frame.affine_inverse() * at
			view.set_instance_shader_parameter("hole", Vector2(from.x, from.z))
		if p.t >= 0.0:
			p.t += delta
			view.set_instance_shader_parameter("gone", minf(1.0, p.t / GOING_S))
			if p.t >= GOING_S:
				p.t = -1.0
				view.visible = false
