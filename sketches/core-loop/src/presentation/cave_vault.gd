extends RefCounted
## The rock roof of a park that lies under ground: high over the roads, domed where a room fell
## in, low toward the walls, with holes the sun falls through. A row in PARKS says where:
##   bed     [z, floor height] at both ends of the park
##   seed    a point inside the cave
##   box     Rect2 the cave lies in
##   low, high   metres of air between the roads and over them
##   domes   {at, r, high}
##   climbs  {box, high}: here a fast ball rides up the wall, so the roof keeps `high` metres of air right up to
##           the rock. The rock there has to stand higher than that
##   tubes   {box, high}: the same for a water tube that rises there
##   holes   {at, r}, and with `beams` [{at, r}] those narrower shafts of light instead of one as wide as the hole
##   top     metres from the floor up to the land above
## A slab of roof that can fall brings its own low piece of roof and its own opening, see SLAB_*.

const NearPlants := preload("res://src/world/near_plants.gd")
const PictureLayers := preload("res://src/core/picture_layers.gd")
const VaultSkin := preload("res://src/presentation/cave_vault.gdshader")
const ShaftSkin := preload("res://src/presentation/cave_shaft.gdshader")

const PARKS := {
	# A hole stands where the sun through it lands on the start, the lamp road, the tube's mouth, the
	# rooms and the bends, and the widest over the shaft at the end, so daylight marks the way.
	# The land above is drawn in cells of 8 m from the box's corner. A small hole with its middle on a corner of
	# that grid can be closed by a piece of land; in the middle of a cell it stays open.
	"park_sinkhole": {
		"bed": [Vector2(-640, -74), Vector2(395, -102)], "seed": Vector2(0, -20), "box": Rect2(-404, -664, 712, 1088),
		"low": 27.0, "high": 43.0, "top": 66.0,
		"domes": [{"at": Vector2(0, -10), "r": 150.0, "high": 60.0}, {"at": Vector2(0, 350), "r": 150.0, "high": 58.0},
			{"at": Vector2(-235, -590), "r": 120.0, "high": 56.0},
			# Room for a slow ball on the west gallery's steam jet, which flies 40 m high.
			{"at": Vector2(-128, -84), "r": 60.0, "high": 58.0}],
		# The lamp road's rock, the great room's and the lake's, and the west side with its galleries.
		"climbs": [{"box": Rect2(-404, -664, 694, 346), "high": 48.0}, {"box": Rect2(-404, 62, 694, 234), "high": 48.0},
			{"box": Rect2(-404, -318, 110, 380), "high": 48.0}],
		# The Warden's three tubes turn upward and come back over their own mouths.
		"tubes": [{"box": Rect2(-158, 345, 125, 42), "high": 50.0}, {"box": Rect2(34, 250, 104, 84), "high": 50.0},
			{"box": Rect2(-131, 214, 110, 112), "high": 54.0}],
		"holes": [{"at": Vector2(-256, -582), "r": 50.0, "open": true}, {"at": Vector2(-188, -440), "r": 11.0}, {"at": Vector2(-7, -336), "r": 17.0, "bright": true},
			{"at": Vector2(-318, -190), "r": 20.0}, {"at": Vector2(205, -180), "r": 14.0}, {"at": Vector2(-12, 34), "r": 25.0},
			{"at": Vector2(64, -4), "r": 13.0, "open": true}, {"at": Vector2(172, 62), "r": 12.0}, {"at": Vector2(-226, 6), "r": 13.0},
			{"at": Vector2(-84, 128), "r": 13.0}, {"at": Vector2(74, 236), "r": 15.0}, {"at": Vector2(-10, 372), "r": 50.0,
				# The wide one lands at the goal, the other in front of it, where the last road comes in.
				"beams": [{"at": Vector2(-4, 374), "r": 12.0}, {"at": Vector2(-26, 345), "r": 8.0}]}]},
}
const CELL_M := 4.0
const COARSE_M := 8.0
const CHUNK := 40
## How far round a place `roof_at` looks for the lowest rock and then evens it out, in cells of the roof.
const SMOOTH_CELLS := 2
const WALL_RISE_M := 24.0
const INTO_ROCK_M := 22.0
## From here to here inside the rock the roof bends down under the rock's own top, so it never ends in the open over a low wall.
const TUCK_FROM_M := 6.0
const TUCK_TO_M := 15.0
const TUCK_UNDER_M := 2.0
const FOOT_AIR_M := 17.0
## The last metres before the wall the roof hangs down like a curtain, steeper than the sun stands,
## so neither the seam nor a line of sun along the top of the wall is ever seen.
const CURTAIN_M := 12.0
const CURTAIN_FROM_M := 15.0
const CURTAIN_LOW_M := 7.0
## How far outside a climb's box the roof comes down to its usual height again.
const CLIMB_EDGE_M := 40.0
## A shadow begins a few metres behind what casts it, so the sun drew a line on the wall right under the roof.
## A second sheet, never seen, casts the shadow there from higher up.
const LID_LIFT_M := 8.0
const LID_REACH_M := 32.0
const LEDGE_M := 4.5
## The opening a loose slab fills, hidden behind the slab's ragged rim, and how far the low roof round it reaches.
const SLAB_HOLE_M := 8.6
const SLAB_REACH_M := 36.0
const SLAB_THICK_M := 1.8
## Dust in the light under a hole. The one marked `bright` stands over the corkscrew's mouth and says: there.
const SHAFT_ALPHA := 0.08
const BRIGHT_ALPHA := 0.16
const SHAFT_SIDES := 12
const SHAFT_SPREAD := 0.25
## Share of the hole's radius and metres above its edge, up the throat to the land above. The wall stays this far over
## the roof beside it: where it came through from above, the sun drew white splinters on the roof.
const THROAT := [Vector2(0.99, 4.0), Vector2(1.10, 6.5), Vector2(1.03, 10.0), Vector2(1.17, 13.0)]
const THROAT_TOP := 1.24
const THROAT_CLEAR_M := 1.5
## Where along its first step the wall is held over the roof.
const THROAT_SHARES: Array[float] = [0.25, 0.5, 0.75]
# What stands for good in the roof's own shadow is drawn on this layer. The sun leaves the layer out of its shadow
# map; every other light and the ball's own lamp go on as before.
const ROOFED := 1 << 13
const ROADS := ["tunnel", "half_pipe", "kicker"]

var _row: Dictionary
var _holes: Array = []
var _slabs: Array = []
var _rows: Array
var _height: Callable
var _task := -1
## Set by stop(). The planning task reads it once a row and leaves.
var _quit := false
var _made: Array = []
var _wide := 0
var _deep := 0
var _wall := PackedFloat32Array()
var _road := PackedFloat32Array()
var _out := PackedFloat32Array()
var _roof := PackedFloat32Array()
var _big := FastNoiseLite.new()
var _small := FastNoiseLite.new()
var _shafts: Array[Node3D] = []
var _way := Vector3.DOWN


## `slabs` are {at, foot, high}: where a loose slab hangs, the ground under it and how far over that.
func _init(row: Dictionary, park_rows: Array, height: Callable, slabs := []) -> void:
	_row = row
	_slabs = slabs
	_holes = (row["holes"] as Array).duplicate()
	for slab: Dictionary in slabs:
		_holes.append({"at": slab["at"], "r": SLAB_HOLE_M, "shut": true})
	_rows = park_rows
	_height = height
	_big.seed = 41
	_big.frequency = 1.0 / 70.0
	_big.fractal_octaves = 3
	_small.seed = 7
	_small.noise_type = FastNoiseLite.TYPE_CELLULAR
	_small.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_small.frequency = 1.0 / 19.0


func start() -> void:
	_task = WorkerThreadPool.add_task(_plan, false, "cave vault")


## Whether the roof is still being worked out behind the game.
func planning() -> bool:
	return _task >= 0 and not WorkerThreadPool.is_task_completed(_task)


# Adds one piece per call and says whether more are left.
func build_next(parent: Node3D) -> bool:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _made.is_empty():
		return false
	var part: Dictionary = _made.pop_back()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part["arrays"])
	var view := MeshInstance3D.new()
	view.name = part["name"]
	view.mesh = mesh
	if part.has("shaft"):
		var hole: Dictionary = part["shaft"]
		view.position = hole["from"]
		view.material_override = _shaft_skin(hole["radius"], part["alpha"])
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.set_meta("tall", hole["tall"])
		view.set_meta("radius", hole["radius"])
		view.add_to_group(&"daylight_shafts")
		_shafts.append(view)
		_aim(view)
	elif part.has("lid"):
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	else:
		var skin := ShaderMaterial.new()
		skin.shader = VaultSkin
		skin.set_shader_parameter("roofed", part["casts"])
		view.material_override = skin
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if part["casts"] \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return not _made.is_empty()


## Gives up a plan that was never built: the task ends within a row and what it made is dropped.
func stop() -> void:
	if _task >= 0:
		_quit = true
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_made.clear()
		_roof = PackedFloat32Array()


static func _shaft_skin(radius_m: float, alpha: float) -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = ShaftSkin
	skin.set_shader_parameter("beam_color", Color(1.0, 0.93, 0.80))
	skin.set_shader_parameter("alpha_scale", alpha)
	skin.set_shader_parameter("radius_m", radius_m)
	skin.set_shader_parameter("spread", SHAFT_SPREAD)
	return skin


## Leans every shaft along the light, `way` pointing down from the sun.
func sun(way: Vector3) -> void:
	_way = way.normalized()
	for view in _shafts:
		if is_instance_valid(view):
			_aim(view)


func _aim(view: Node3D) -> void:
	var fall := _way * (float(view.get_meta("tall")) / maxf(-_way.y, 0.2))
	view.basis = Basis(Vector3.RIGHT, -fall, Vector3.BACK)


## The lowest rock over a place, in world height.
func ceiling(x: float, z: float) -> float:
	var wall := _read(_wall, x, z)
	var road := _read(_road, x, z)
	var air := lerpf(float(_row["low"]), float(_row["high"]), 1.0 - smoothstep(10.0, 58.0, road))
	for dome: Dictionary in _row["domes"]:
		var t := 1.0 - Vector2(x, z).distance_to(dome["at"]) / float(dome["r"])
		if t > 0.0:
			air = lerpf(air, float(dome["high"]), smoothstep(0.0, 0.75, t))
	var open := smoothstep(2.0, 48.0, wall)
	air = lerpf(FOOT_AIR_M, air, sqrt(open))
	var climb := 0.0
	for place: Dictionary in (_row.get("climbs", []) as Array) + (_row.get("tubes", []) as Array):
		var box: Rect2 = place["box"]
		var off := Vector2(x, z).distance_to(Vector2(x, z).clamp(box.position, box.end))
		var share := 1.0 - smoothstep(0.0, CLIMB_EDGE_M, off)
		air = maxf(air, lerpf(air, float(place["high"]), share))
		climb = maxf(climb, share)
	air += _big.get_noise_2d(x, z) * 13.0 * (0.35 + 0.65 * open)
	# Beds break off in steps, so the roof climbs in ledges and not in a slope.
	var beds := air / LEDGE_M
	air = lerpf(air, LEDGE_M * (floorf(beds) + smoothstep(0.62, 1.0, beds - floorf(beds))), 0.8)
	air += (_small.get_noise_2d(x, z) + 0.6) * -2.6 * (0.3 + 0.7 * open)
	if wall < CURTAIN_FROM_M:
		air = maxf(air - CURTAIN_M * (1.0 - climb) * (1.0 - smoothstep(4.0, CURTAIN_FROM_M, wall)), minf(air, CURTAIN_LOW_M))
	var y := floor_at(z) + air
	for slab: Dictionary in _slabs:
		var off := Vector2(x, z).distance_to(slab["at"])
		if off < SLAB_REACH_M:
			var held: float = float(slab["foot"]) + float(slab["high"]) + SLAB_THICK_M
			var share := (off - 11.0) / (SLAB_REACH_M - 11.0) + 0.10 * _small.get_noise_2d(x, z)
			y = lerpf(held, y, smoothstep(0.0, 1.0, share))
	var into := _read(_out, x, z)
	if into > TUCK_FROM_M:
		var top := INF
		for step: Vector2 in [Vector2.ZERO, Vector2(CELL_M, 0) * 0.5, Vector2(-CELL_M, 0) * 0.5, Vector2(0, CELL_M) * 0.5, Vector2(0, -CELL_M) * 0.5]:
			top = minf(top, float(_height.call(Vector2(x, z) + step)))
		y = lerpf(y, minf(y, top - TUCK_UNDER_M), smoothstep(TUCK_FROM_M, TUCK_TO_M, into))
	return y


## Whether the sun can never reach any of `box`: all of it is under the roof, and no line from it to the sun comes near
## a hole. Such a thing stands in the shadow of the roof and its walls, so one of its own is drawn for nobody.
func shades(box: AABB) -> bool:
	if _task >= 0 or _roof.is_empty() or _way.y > -0.1:
		return false
	var mid := box.get_center()
	var reach := Vector2(box.size.x, box.size.z).length() * 0.5
	var roof := _read(_roof, mid.x, mid.z, CELL_M)
	var land := roof + LID_LIFT_M + float(_row["top"]) - float(_row["low"])
	var area: Rect2 = _row["box"]
	if box.end.y > roof or not area.grow(-reach - CHUNK).has_point(Vector2(mid.x, mid.z)):
		return false
	# From the thing's foot to the top of the land the line to the sun runs over this stretch of ground.
	var lean := Vector2(_way.x, _way.z) / _way.y
	var from := Vector2(mid.x, mid.z)
	var to := from + lean * (land - box.position.y)
	for hole: Dictionary in _holes:
		var near := Geometry2D.get_closest_point_to_segment(hole["at"], from, to)
		if near.distance_to(hole["at"]) < float(hole["r"]) * THROAT_TOP + reach + COARSE_M:
			return false
	return true


## Moves what the roof shades for good to the layer the sun casts no shadow for. Hand it only what stands still, and
## never the ground or the roof, which are what does the shading. Plants gathered round the camera do not stand still.
func shade(views: Array[Node]) -> void:
	for i in views.size():
		if not is_instance_valid(views[i]):
			continue
		var view := views[i] as GeometryInstance3D
		if view != null and view.layers == 1 and not view is NearPlants \
				and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
				and shades(view.global_transform * view.get_aabb()):
			PictureLayers.put(view, ROOFED)


## A smooth height under the drawn roof, cheap enough for every frame, for whoever has to stay below it.
## INF until the roof stands and in a hole marked `open`, where a ball gets out; any other hole counts as shut.
func roof_at(x: float, z: float) -> float:
	if _task >= 0 or _roof.is_empty():
		return INF
	for hole: Dictionary in _holes:
		if hole.has("open"):
			var off: Vector2 = Vector2(x, z) - hole["at"]
			if off.length() < rim(hole, off.angle()):
				return INF
	return _read(_roof, x, z, CELL_M)


func floor_at(z: float) -> float:
	var bed: Array = _row["bed"]
	return remap(z, bed[0].x, bed[1].x, bed[0].y, bed[1].y)


static func rim(hole: Dictionary, a: float) -> float:
	var turn := float(hole["at"].x) * 0.37 + float(hole["at"].y) * 0.11
	return float(hole["r"]) * (1.0 + 0.16 * sin(3.0 * a + turn) + 0.09 * sin(5.0 * a - 2.0 * turn) + 0.05 * sin(11.0 * a + turn))


func _plan() -> void:
	_measure()
	if _quit:
		return
	_sheet(false)
	_sheet(true)
	for hole: Dictionary in _holes:
		if hole.has("shut"):
			continue
		for beam: Dictionary in hole.get("beams", [hole]):
			if _quit:
				return
			_shaft(beam["at"], beam["r"], BRIGHT_ALPHA if hole.has("bright") else SHAFT_ALPHA)


# How far every place is from the wall, from the nearest road and, outside, from the cave.
func _measure() -> void:
	var box: Rect2 = _row["box"]
	_wide = int(box.size.x / COARSE_M) + 1
	_deep = int(box.size.y / COARSE_M) + 1
	var rock := PackedByteArray()
	rock.resize(_wide * _deep)
	rock.fill(1)
	var seed_cell := Vector2i(((_row["seed"] as Vector2) - box.position) / COARSE_M)
	var queue: Array[Vector2i] = [seed_cell]
	rock[seed_cell.y * _wide + seed_cell.x] = 0
	while not queue.is_empty() and not _quit:
		var at: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var to := at + step
			if to.x < 0 or to.y < 0 or to.x >= _wide or to.y >= _deep or rock[to.y * _wide + to.x] == 0:
				continue
			var x := box.position.x + to.x * COARSE_M
			var z := box.position.y + to.y * COARSE_M
			if float(_height.call(Vector2(x, z))) < floor_at(z) + WALL_RISE_M:
				rock[to.y * _wide + to.x] = 0
				queue.append(to)
	if _quit:
		return
	_wall.resize(rock.size())
	_road.resize(rock.size())
	_out.resize(rock.size())
	_road.fill(1e6)
	for i in rock.size():
		_wall[i] = 0.0 if rock[i] == 1 else 1e6
		_out[i] = 1e6 if rock[i] == 1 else 0.0
	for row: Dictionary in _rows:
		if not String(row["element"]) in ROADS:
			continue
		var way := Vector2.DOWN.rotated(-deg_to_rad(float(row["yaw_deg"])))
		var half := float(row["size"][0]) * 0.5
		var at := -half
		while at <= half:
			var cell := Vector2i(((Vector2(row["at"][0], row["at"][1]) + way * at - box.position) / COARSE_M).round())
			if cell.x >= 0 and cell.y >= 0 and cell.x < _wide and cell.y < _deep:
				_road[cell.y * _wide + cell.x] = 0.0
			at += COARSE_M * 0.5
	for field: PackedFloat32Array in [_wall, _road, _out]:
		_spread(field)


func _spread(field: PackedFloat32Array) -> void:
	const DIAGONAL := COARSE_M * 1.4142
	for y in _deep:
		if _quit:
			return
		for x in _wide:
			var i := y * _wide + x
			var best := field[i]
			if x > 0: best = minf(best, field[i - 1] + COARSE_M)
			if y > 0: best = minf(best, field[i - _wide] + COARSE_M)
			if x > 0 and y > 0: best = minf(best, field[i - _wide - 1] + DIAGONAL)
			if x < _wide - 1 and y > 0: best = minf(best, field[i - _wide + 1] + DIAGONAL)
			field[i] = best
	for y in range(_deep - 1, -1, -1):
		if _quit:
			return
		for x in range(_wide - 1, -1, -1):
			var i := y * _wide + x
			var best := field[i]
			if x < _wide - 1: best = minf(best, field[i + 1] + COARSE_M)
			if y < _deep - 1: best = minf(best, field[i + _wide] + COARSE_M)
			if x < _wide - 1 and y < _deep - 1: best = minf(best, field[i + _wide + 1] + DIAGONAL)
			if x > 0 and y < _deep - 1: best = minf(best, field[i + _wide - 1] + DIAGONAL)
			field[i] = best


func _read(field: PackedFloat32Array, x: float, z: float, step := COARSE_M) -> float:
	var box: Rect2 = _row["box"]
	var wide := int(box.size.x / step) + 1
	var deep := int(box.size.y / step) + 1
	var u := clampf((x - box.position.x) / step, 0.0, wide - 1.001)
	var v := clampf((z - box.position.y) / step, 0.0, deep - 1.001)
	var i := int(v) * wide + int(u)
	var fu := u - int(u)
	var fv := v - int(v)
	return lerpf(lerpf(field[i], field[i + 1], fu), lerpf(field[i + wide], field[i + wide + 1], fu), fv)


# The lowest rock near every place, then the mean of those. Every value that goes into a place's mean
# is a lowest over a patch that holds the place, so the result never stands above the rock there.
func _smooth(field: PackedFloat32Array, wide: int, deep: int) -> void:
	for lowest: bool in [true, false]:
		for along: int in [1, wide]:
			if _quit:
				return
			var from := field.duplicate()
			var steps := wide if along == 1 else deep
			for k in field.size():
				var here := posmod(k, wide) if along == 1 else floori(float(k) / wide)
				var got := INF if lowest else 0.0
				for n in range(-SMOOTH_CELLS, SMOOTH_CELLS + 1):
					var value := from[k + (clampi(here + n, 0, steps - 1) - here) * along]
					got = minf(got, value) if lowest else got + value
				field[k] = got if lowest else got / (2 * SMOOTH_CELLS + 1)


# The roof seen from below, or the land on top of it. Points inside a hole move out to its rim,
# and a cell with nothing left goes.
func _sheet(land: bool) -> void:
	var step := COARSE_M if land else CELL_M
	var box: Rect2 = _row["box"]
	var wide := int(box.size.x / step) + 1
	var deep := int(box.size.y / step) + 1
	var points := PackedVector3Array()
	points.resize(wide * deep)
	var kind := PackedByteArray()
	kind.resize(wide * deep)
	var heights := PackedFloat32Array()
	heights.resize(0 if land else wide * deep)
	for j in deep:
		if _quit:
			return
		for i in wide:
			var at := box.position + Vector2(i, j) * step
			var k := j * wide + i
			if not land:
				heights[k] = ceiling(at.x, at.y)
			if _read(_out, at.x, at.y) > INTO_ROCK_M:
				kind[k] = 2
				continue
			for hole: Dictionary in _holes:
				var off: Vector2 = at - (hole["at"] as Vector2)
				if off.length() < float(hole["r"]) * 1.4:
					var reach := rim(hole, off.angle())
					if off.length() < reach:
						kind[k] = 1
						at = (hole["at"] as Vector2) + (off.normalized() if off.length() > 0.01 else Vector2.RIGHT) * reach
			points[k] = Vector3(at.x, _land(at.x, at.y) if land else ceiling(at.x, at.y), at.y)
	if not land:
		_smooth(heights, wide, deep)
		_roof = heights
		for index in _holes.size():
			_throat(index, points, kind, wide)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for j in range(1, deep - 1):
		if _quit:
			return
		for i in range(1, wide - 1):
			var k := j * wide + i
			var n := (points[k + wide] - points[k - wide]).cross(points[k + 1] - points[k - 1])
			normals[k] = n.normalized() * (1.0 if land else -1.0)
	for cj in range(0, deep - 1, CHUNK):
		for ci in range(0, wide - 1, CHUNK):
			if _quit:
				return
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var order := PackedInt32Array()
			var seen := {}
			var lid := PackedVector3Array()
			for j in range(cj, mini(cj + CHUNK, deep - 1)):
				for i in range(ci, mini(ci + CHUNK, wide - 1)):
					var quad := [j * wide + i, j * wide + i + 1, (j + 1) * wide + i + 1, (j + 1) * wide + i]
					if not _drawn(kind, wide, i, j):
						continue
					for corner: int in (_lying(points, quad) if land else [0, 2, 1, 0, 3, 2]):
						var k: int = quad[corner]
						if not seen.has(k):
							seen[k] = verts.size()
							verts.append(points[k])
							norms.append(normals[k])
						order.append(seen[k])
						if not land and _read(_wall, points[quad[0]].x, points[quad[0]].z) < LID_REACH_M:
							lid.append(points[k] + Vector3.UP * LID_LIFT_M)
			if order.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_INDEX] = order
			_made.append({"name": ("Land%d_%d" if land else "Vault%d_%d") % [ci, cj], "arrays": arrays, "casts": not land})
			if not lid.is_empty():
				# Turned over, so its front looks at the sun.
				lid.reverse()
				var over := []
				over.resize(Mesh.ARRAY_MAX)
				over[Mesh.ARRAY_VERTEX] = lid
				_made.append({"name": "Lid%d_%d" % [ci, cj], "arrays": over, "lid": true})


func _land(x: float, z: float) -> float:
	return floor_at(z) + float(_row["top"]) + _big.get_noise_2d(x * 0.8 + 300.0, z * 0.8) * 5.0


# The halves of a cell of the land that lie the right way up. Where its points moved out to a ragged rim, a half can
# turn over: from the cave it was seen as a pale splinter hanging free in the opening.
func _lying(points: PackedVector3Array, quad: Array) -> Array:
	var out := []
	for half: Array in [[0, 1, 2], [0, 2, 3]]:
		var from := points[quad[half[0]]]
		if (points[quad[half[2]]] - from).cross(points[quad[half[1]]] - from).y > 0.0:
			out.append_array(half)
	return out


# Whether a cell of the sheet keeps a piece of rock: none in a hole and none too deep in the wall.
func _drawn(kind: PackedByteArray, wide: int, i: int, j: int) -> bool:
	var least := 2
	for k: int in [j * wide + i, j * wide + i + 1, (j + 1) * wide + i + 1, (j + 1) * wide + i]:
		if kind[k] == 2:
			return false
		least = mini(least, kind[k])
	return least == 0


# The wall of an opening. It stands on the very points where the roof ends, so no sky shows between the two.
func _throat(index: int, points: PackedVector3Array, kind: PackedByteArray, wide: int) -> void:
	var hole: Dictionary = _holes[index]
	var middle := Vector2i(((hole["at"] as Vector2) - (_row["box"] as Rect2).position) / CELL_M)
	var reach := int(float(hole["r"]) * 1.4 / CELL_M) + 2
	var last := Vector2i(wide, floori(float(points.size()) / wide)) - Vector2i(2, 2)
	var lines := {}
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for j in range(maxi(middle.y - reach, 1), mini(middle.y + reach, last.y) + 1):
		if _quit:
			return
		for i in range(maxi(middle.x - reach, 1), mini(middle.x + reach, last.x) + 1):
			var k := j * wide + i
			# A side of the grid between a cell that is drawn and one that is not.
			for side: Array in [[k, k + 1, Vector2i(i, j - 1)], [k, k + wide, Vector2i(i - 1, j)]]:
				var beside: Vector2i = side[2]
				if kind[side[0]] != 1 or kind[side[1]] != 1 or _drawn(kind, wide, i, j) == _drawn(kind, wide, beside.x, beside.y):
					continue
				var a: Vector3 = points[side[0]]
				var b: Vector3 = points[side[1]]
				# The wall looks at the open cell, also where the ragged edge doubles back on itself.
				if _drawn(kind, wide, i, j) == (int(side[1]) == k + 1):
					var swap := a
					a = b
					b = swap
				for foot: Vector3 in [a, b]:
					if not lines.has(foot):
						lines[foot] = _throat_line(hole, foot)
				var left: PackedVector3Array = lines[a]
				var right: PackedVector3Array = lines[b]
				for n in left.size() - 1:
					for tri: PackedVector3Array in [PackedVector3Array([left[n], right[n + 1], right[n]]), PackedVector3Array([left[n], left[n + 1], right[n + 1]])]:
						var face := (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
						for p: Vector3 in tri:
							verts.append(p)
							norms.append(face)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	_made.append({"name": "Throat%d" % index, "arrays": arrays, "casts": false})


# From a point on the roof's edge up to the land.
func _throat_line(hole: Dictionary, foot: Vector3) -> PackedVector3Array:
	var off: Vector2 = Vector2(foot.x, foot.z) - (hole["at"] as Vector2)
	var high := _land(foot.x, foot.z) + 0.4
	var line := PackedVector3Array([foot])
	for step: Vector2 in THROAT:
		var y := minf(foot.y + step.y, high - 1.0)
		var broken := _small.get_noise_3d(foot.x * 2.0, y * 2.0, foot.z * 2.0) * 1.4
		var at: Vector2 = (hole["at"] as Vector2) + off * step.x + off.normalized() * broken
		y = maxf(y, ceiling(at.x, at.y) + THROAT_CLEAR_M)
		if line.size() == 1:
			# On its first step the wall climbs over the roof next to it, also where the roof climbs faster than it runs.
			for share: float in THROAT_SHARES:
				var between := Vector2(foot.x, foot.z).lerp(at, share)
				y = maxf(y, foot.y + (ceiling(between.x, between.y) - foot.y) / share + THROAT_CLEAR_M)
		line.append(Vector3(at.x, y, at.y))
	var top: Vector2 = (hole["at"] as Vector2) + off * THROAT_TOP
	line.append(Vector3(top.x, maxf(high, line[-1].y + 1.0), top.y))
	return line


# The room for the lit air under a hole, one metre tall and leaning along the light once it is placed.
# It only holds the light, which ShaftSkin draws round its middle.
func _shaft(at: Vector2, radius: float, alpha: float) -> void:
	var from := Vector3(at.x, ceiling(at.x, at.y) + 3.0, at.y)
	var wide := radius * (1.0 + SHAFT_SPREAD) / cos(PI / SHAFT_SIDES)
	var verts := PackedVector3Array()
	for i in SHAFT_SIDES:
		var here := Vector2.from_angle(TAU * i / SHAFT_SIDES) * wide
		var next := Vector2.from_angle(TAU * (i + 1) / SHAFT_SIDES) * wide
		var high: Array[Vector3] = [Vector3(here.x, 0.0, here.y), Vector3(next.x, 0.0, next.y)]
		var low: Array[Vector3] = [high[0] + Vector3.DOWN, high[1] + Vector3.DOWN]
		for p: Vector3 in [high[0], low[1], high[1], high[0], low[0], low[1], Vector3.ZERO, high[0], high[1], Vector3.DOWN, low[1], low[0]]:
			verts.append(p)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	_made.append({"name": "SkylightShaft_%d_%d" % [at.x, at.y], "arrays": arrays, "alpha": alpha,
		"shaft": {"from": from, "radius": radius, "tall": from.y - float(_height.call(at)) + 1.0}})
