extends Node3D
## Dresses a park's channels (`pipe_rows`, src/world/park/pipe_works.gd) as riveted steel on trusses. Everything is
## built along the same path the ball rolls on, so a row that bends or moves takes its plates, ribs and legs along.
## The ridden face lies exactly on the solid one; all other iron keeps outside it.

const AppShell := preload("res://src/core/app_shell.gd")
const PipeSweep := preload("res://src/world/park/pipe_sweep.gd")
const Heavy := preload("res://src/core/heavy.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const Iron := preload("res://src/presentation/riveted_iron.gd")
const BracedPlate := preload("res://src/presentation/braced_plate.gd")
const WorksSound := preload("res://src/presentation/works_sound.gd")
const SunShafts := preload("res://src/presentation/sun_shafts.gd")
const TornWall := preload("res://src/presentation/torn_wall.gd")
const ChimneySmoke := preload("res://src/presentation/chimney_smoke.gd")
const BoilerHouse := preload("res://src/presentation/boiler_house.gd")
const TurbineRunner := preload("res://src/presentation/turbine_runner.gd")
const StandingWall := preload("res://src/presentation/standing_wall.gd")
const OpenShell := preload("res://src/presentation/open_shell.gd")

## Steps of the path to one plate, one rib and half a truss bay.
const COURSE := 3
const STRAKE_M := 2.6
const SKIN_M := 0.05
const RIB_M := 0.5
## Where a wall that stands free rises out of the ground, a cream band this deep follows its edge, so its shape can be seen
## from beside it.
const END_BAND_M := 1.7
const END_BAND_PROUD_M := 0.03
const BRACE_FROM_M := 5.0
const CHUNK := 8
## Steps to one pour of a ramp.
const POUR := 6
## One ring of a main.
const RING_M := 3.1
## How far one can see into a cut main.
const DARK_RINGS := 6
## How much of the daylight reaches the lining of an outlet just inside its mouth.
const LINED := 0.8
const IRON_RANGE_M := 420.0
## A thin board whose foot is higher than this stands on towers.
const HANGS_M := 24.0
## Every how many frames of a channel are enough to tell its two sides apart.
const MIDDLE_STEP := 8
## From the outside of a wall to clear air in the room.
const WALL_IN_M := 1.4
## A prop taller than this hides windows in the puddles.
const BULK_M := 6.0
## The light through a fire door: how far before the door it hangs, and how far it carries.
const FIRE_OUT_M := 0.2
const FIRE_REACH_M := 7.0
const HALL_DAYLIGHT := 0.42
const BAY_M := 7.4
const PIER_WIDE_M := 1.1
## Where a window starts and ends, as shares of its wall.
const SILL := 0.45
const HEAD := 0.86
const INSET_M := 0.22
## A wall whose foot is this far over the floor stands on a girder.
const DOOR_M := 5.0
const PANES := 4
const SHARDS := 34
## Panes that fell out whole.
const MISSING := 0.07
const FLOOR_M := 3.0
const MODELS := "res://assets/models/world_one/"
## The light of a room is in it, so the first start can tell that one stands.
const ROOM_GROUP := &"room_light"
## What the walls of the hall throw back at each other, in place of the open sky.
const HALL_AMBIENT := Color(0.40, 0.36, 0.31)
const HALL_AMBIENT_ENERGY := 1.0
## The way the day falls through the windows of the hall: steep enough to reach the channel under them.
const HALL_DAY := Vector3(0.66, -0.70, 0.27)
const FLOOR_LIFT_M := 0.03
## A bank that dips under the floor lies on it as plates instead.
const LAID_M := 0.07
## Iron under a channel keeps this far above the channel that runs below it, and rods carry it from the roof.
const CLEAR_M := 9.0
## A ball thrown up by a channel this far below flies through the room under this one, so no truss hangs into it.
const FLIGHT_M := 18.0
const EDGE_GIRDER_M := 1.1
const ROD_M := 0.09
const RAIL_BAR_M := 0.09
## Over its first metres a ramp's side is so low that it looks like a way up, but a ball that crosses it there is
## thrown. Its edge has short blocks of iron and teal there, seen from the side; cream would call the ball in.
const LOW_SIDE_M := 16.0
const RAIL_POST := 3
## The skirt of a channel stands under its rim, outside the plates.
const PROUD_M := 0.36
## Every how many metres of a bank a painted course comes down it.
const BAND_EVERY := 8
const LITTER := 70
## A row that gives way goes this far down, in this time.
const SINKS_M := 20.0
const SINKS_S := 1.1
## The mouth of an outlet: how thick its flange is, how far apart its bolts sit, how deep in its bars stand.
const LIP_M := 0.42
const BOLT_M := 0.75
const RACK_IN_M := 1.6

## A place on the channel's section: `s` metres round it from the middle, negative on the left.
class Spot:
	var at: Vector3
	var out: Vector3
	var across: Vector3


var _dice := RandomNumberGenerator.new()
var _skylights := {}
## The channel being drawn shows its back to a yard: see `back` in pipe_sweep.gd.
var _banked := false
## What the edge of a channel takes turns with: cream, and yellow where the road goes high.
var _stripe := Iron.Paint.CREAM
## The room the boards close in. Nothing in there sees the sky.
var _hall := AABB()
## Openings where the sun may fall in, as SunShafts.open takes them.
var _sunlit := []
## Where a fire door stands and the way it looks.
var _fires: Array[Array] = []


## The plates of a park's rows, piled up on worker threads. They belong to nobody until dress() takes them.
class Raised extends RefCounted:
	var rows: Array
	var hall := AABB()
	## Each part with its node, in the order of the rows, and the parts of the room after them.
	var parts: Array[Node3D] = []
	var _task := -1

	func start(jobs: Array[Callable], workers: int, urgent: bool) -> void:
		_task = WorkerThreadPool.add_group_task(_work.bind(jobs), jobs.size(), workers, urgent, "dress the pipe works")

	func finish() -> void:
		if _task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(_task)
			_task = -1

	## For whoever does not dress with them.
	func drop() -> void:
		finish()
		for part in parts:
			part.free()
		parts.clear()

	static func _work(k: int, jobs: Array[Callable]) -> void:
		jobs[k].call()


## Begins the plates of `rows`, each row a part of its own. `ahead`: a picture is moving meanwhile, so half of the
## threads stay free for it.
static func raise(rows: Array, ground: Callable, ahead := false) -> Raised:
	var script := load("res://src/presentation/pipe_look.gd") as GDScript
	Iron.steel()
	Iron.bleached()
	Iron.concrete()
	Iron.glass()
	var out := Raised.new()
	out.rows = rows
	var hall := _hall_of(rows)
	out.hall = hall
	var jobs: Array[Callable] = []
	for row: Dictionary in rows:
		if PipeWorks.validate_row(row) != "":
			continue
		var part := script.new() as Node3D
		part.name = String(row["id"])
		part._hall = hall
		out.parts.append(part)
		match row["kind"]:
			"channel" when row.has("skirt_to") and float(row.get("flow_mps", 0.0)) == 0.0:
				jobs.append(part.ramp.bind(row))
			"channel":
				jobs.append(part._channel_among.bind(row, ground, rows))
			"board" when row.get("torn", false):
				jobs.append(TornWall.raise.bind(part, row, part._dice))
			"board":
				jobs.append(part.screen.bind(row, ground) if _hangs(row) else part.slab.bind(row))
			"pipe":
				jobs.append(part.main.bind(row, ground, _joins(row, rows, ground), row.get("chimney", false), row.get("outlet", false)))
			"post":
				jobs.append(part.post.bind(row))
			"runner":
				# The iron on its own, so that it can give on its pad under a blow.
				var iron := Node3D.new()
				iron.name = "Iron"
				part.add_child(iron)
				jobs.append(TurbineRunner.stand.bind(part, iron, row, deg_to_rad(float(row["tilt_deg"])), part._dice))
	if hall.size != Vector3.ZERO:
		var part := script.new() as Node3D
		part.name = "hall"
		part._hall = hall
		out.parts.append(part)
		jobs.append(part.hall_floor.bind(rows, ground))
		var boilers := rows.filter(func(row: Dictionary) -> bool: return row.has("main_at"))
		if not boilers.is_empty():
			var pipes := script.new() as Node3D
			pipes.name = "boiler_pipes"
			out.parts.append(pipes)
			jobs.append(BoilerHouse.plumb.bind(pipes, boilers, rows.filter(func(row: Dictionary) -> bool: return row.get("chimney", false)),
				hall.end.y + WALL_IN_M, HALL_DAYLIGHT, pipes._dice))
	# The stand-in renderer of a game without a screen loses meshes when two threads make them at once.
	var workers := 1 if AppShell.headless() else maxi(1, OS.get_processor_count() / 2) if ahead else -1
	out.start(jobs, workers, not ahead)
	if ahead and AppShell.headless():
		out.finish()
	return out


## Dresses what `works` built from `rows` and hides the grey faces it stands in for, with the plates of `raised` when
## somebody had them made before.
static func dress(works: Node3D, rows: Array, ground: Callable, raised: Raised = null) -> Node3D:
	var whole := Node3D.new()
	whole.name = "PipeLook"
	works.add_child(whole)
	if raised == null:
		raised = raise(rows, ground)
	var hall := raised.hall
	_mirror(hall, rows)
	var of := {}
	for part in raised.parts:
		of[String(part.name)] = part
	# The threads still work on the plates. These parts have none.
	for row: Dictionary in rows:
		var id := String(row.get("id", ""))
		if not works.has_node(id):
			continue
		if row["kind"] != "kicker":
			_clear(works.get_node(id))
		match row["kind"]:
			"kicker":
				of[id].skylight(row, works.get_node(id).get_child(1))
				works.kicker_broke.connect(of[id].shatter)
			"prop":
				of[id].prop(row)
			"crane":
				of[id].crane(row, works.crane(id))
	raised.finish()
	var parts := raised.parts
	# Only now: until here a thread hung the pad beside this iron.
	for row: Dictionary in rows:
		if row["kind"] == "runner" and row.has("solid") and works.has_node(String(row["id"])):
			Heavy.draw(works.get_node(String(row["id"])).get_child(-1) as Node3D, of[String(row["id"])].get_node("Iron"))
	for row: Dictionary in rows:
		if row.get("kind", "") == "pipe" and row.has("smoke_m") and of.has(String(row["id"])):
			ChimneySmoke.over(of[String(row["id"])], Vector3(row["from"][0], row["from"][1], row["from"][2]), float(row["radius"]), float(row["smoke_m"]))
	var shafts := SunShafts.new()
	shafts.floor_y = hall.position.y
	shafts.day = HALL_DAY.normalized()
	var fires := PackedVector4Array()
	var ways := PackedVector3Array()
	for part in parts:
		for hole: Array in part._sunlit:
			shafts.open.callv(hole)
		for fire: Array in part._fires:
			fires.append(Vector4(fire[0].x, fire[0].y, fire[0].z, FIRE_REACH_M))
			ways.append(fire[1])
		whole.add_child(part)
	for row: Dictionary in rows:
		var id := String(row["id"])
		if row.get("kind", "") == "board" and whole.has_node(id):
			for view: MeshInstance3D in whole.get_node(id).find_children("*", "MeshInstance3D", false, false):
				view.layers = 1 << (SunShafts.WindowLamps.WALL_LAYER - 1)
		elif row.get("kind", "") == "post" and whole.has_node(id) and works.has_node(id):
			var knob := works.get_node(id) as Node3D
			var at := Vector3(row["at"][0], row["at"][1], row["at"][2])
			for view: MeshInstance3D in whole.get_node(id).find_children("*", "MeshInstance3D", false, false):
				view.reparent(knob, false)
				view.position = -at
	whole.add_child(shafts)
	fires.resize(4)
	ways.resize(4)
	for near: ShaderMaterial in [Iron.steel(), Iron.bleached(), Iron.concrete()]:
		near.set_shader_parameter("hall_fires", fires)
		near.set_shader_parameter("hall_fire_ways", ways)
	for row: Dictionary in rows:
		if StandingWall.stands(row) and whole.has_node(String(row["id"])):
			var wall := StandingWall.new()
			whole.get_node(String(row["id"])).add_child(wall)
			wall.watch(works, row, whole.get_node(String(row["id"])), ground)
		elif row.get("kind", "") == "channel" and whole.has_node(String(row["id"])):
			var shell := OpenShell.new()
			whole.add_child(shell)
			shell.watch(works, row, whole.get_node(String(row["id"])))
	if hall.size != Vector3.ZERO:
		whole.add_child(_indoors(hall))
	var sound := WorksSound.new()
	whole.add_child(sound)
	sound.follow(works, rows)
	works.sank.connect(_sinks.bind(whole, rows))
	for row: Dictionary in rows:
		if row.get("kind", "") == "channel" and not works.stands(String(row["id"])):
			_sinks(String(row["id"]), false, whole, rows)
	return whole


## It goes down into the ground like a sluice that is let go.
static func _sinks(id: String, seen: bool, whole: Node3D, rows: Array) -> void:
	var part := whole.get_node_or_null(id) as Node3D
	if part == null:
		return
	if not seen:
		part.queue_free()
		return
	var path := PipeSweep.frames(rows.filter(func(row: Dictionary) -> bool: return row["id"] == id)[0])
	WorksSound.one_shot("works_door_burst", whole, path[path.size() / 2].at)
	var down := part.create_tween()
	down.tween_property(part, "position:y", part.position.y - SINKS_M, SINKS_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	down.tween_callback(part.queue_free)


## Keeps the light of the sky out of the room, for the ball and the enemies in it too.
static func _indoors(hall: AABB) -> ReflectionProbe:
	var probe := ReflectionProbe.new()
	probe.add_to_group(ROOM_GROUP)
	probe.interior = true
	probe.box_projection = true
	probe.size = hall.size
	probe.position = hall.get_center()
	probe.blend_distance = 1.5
	probe.max_distance = hall.size.length()
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = HALL_AMBIENT
	probe.ambient_color_energy = HALL_AMBIENT_ENERGY
	return probe


## The paths of the channels this one opens into.
static func _others(row: Dictionary, rows: Array) -> Array:
	return rows.filter(func(other: Dictionary) -> bool: return row.get("merges", []).has(other.get("id"))).map(PipeSweep.frames)


## The paths of the outdoor channels a ball could fly up from under this one.
static func _below(row: Dictionary, rows: Array) -> Array:
	return rows.filter(func(other: Dictionary) -> bool:
		return other["kind"] == "channel" and float(other["at"][1]) > 0.0 and float(other["at"][1]) < float(row["at"][1])).map(PipeSweep.frames)


## Whether the lower end of a main meets another one or the ground.
static func _joins(row: Dictionary, rows: Array, ground: Callable) -> bool:
	if row.get("torn", false):
		return false
	var end: Array = row["from"]
	if absf(float(end[1]) - float(ground.call(float(end[0]), float(end[2])))) < 1.0:
		return true
	for other: Dictionary in rows:
		if other.get("kind", "") == "pipe" and other["id"] != row["id"] and (other["to"] == end or other["from"] == end):
			return true
	return false


static func _hall_of(rows: Array) -> AABB:
	var out := AABB()
	for row: Dictionary in rows:
		if row.get("kind", "") != "board" or row.get("torn", false) or _hangs(row):
			continue
		var size := Vector3(row["size"][0], row["size"][1], row["size"][2])
		var part := AABB(Vector3(row["at"][0], row["at"][1], row["at"][2]) - size * 0.5, size)
		out = part if out.size == Vector3.ZERO else out.merge(part)
	return out.grow(-WALL_IN_M) if out.size != Vector3.ZERO else out


## Tells the wet surfaces where the windows of the room are, and which big things stand before them.
static func _mirror(hall: AABB, rows: Array) -> void:
	var bulks := PackedVector4Array()
	# Over a wide doorway the wall has no windows.
	var blank := Vector2.ZERO
	for row: Dictionary in rows:
		if row["kind"] == "prop" and row.has("solid") and float(row["solid"][1]) > BULK_M and bulks.size() < 4:
			var size := Vector3(row["solid"][0], row["solid"][1], row["solid"][2])
			bulks.append(Vector4(row["at"][0], row["at"][1] + size.y * 0.64, row["at"][2], maxf(size.x, size.z) * 0.57))
		elif row["kind"] == "board" and float(row["size"][2]) > float(row["size"][0]) and float(row["at"][0]) < hall.get_center().x \
				and not row.get("torn", false) and float(row["at"][1]) - float(row["size"][1]) * 0.5 > hall.position.y + DOOR_M:
			blank = Vector2(row["at"][2] - row["size"][2] * 0.5, row["at"][2] + row["size"][2] * 0.5)
	bulks.resize(4)
	var low := hall.position - Vector3.UP * WALL_IN_M
	var tall := hall.size.y + WALL_IN_M * 2.0
	for wet: ShaderMaterial in [Iron.steel(), Iron.bleached(), Iron.concrete()]:
		wet.set_shader_parameter("hall_low", low)
		wet.set_shader_parameter("hall_bulks", bulks)
		wet.set_shader_parameter("hall_blank", blank)
		wet.set_shader_parameter("hall_high", low + Vector3(hall.size.x, tall, hall.size.z) if hall.size != Vector3.ZERO else low)
		wet.set_shader_parameter("hall_windows", Vector4(BAY_M, (BAY_M - PIER_WIDE_M) * 0.5, tall * SILL, tall * HEAD))


static func _hangs(row: Dictionary) -> bool:
	return float(row["at"][1]) - float(row["size"][1]) * 0.5 > HANGS_M and float(row["size"][2]) < 3.0


func _daylight(p: Vector3) -> float:
	return HALL_DAYLIGHT if _hall.has_point(p) else 1.0


static func _clear(built: Node) -> void:
	for grey: MeshInstance3D in built.find_children("*", "MeshInstance3D", true, false):
		grey.visible = false


## Slabs over the bare ground of the room, and the sun that falls in where its roof is open.
func hall_floor(rows: Array, ground: Callable) -> void:
	_dice.seed = 7
	for row in rows:
		for hole: Array in row.get("holes", []):
			var corner := Vector3(float(hole[0]) - float(hole[2]), _hall.end.y, float(hole[1]) - float(hole[3]))
			_sunlit.append([corner, Vector3(float(hole[2]) * 2.0, 0.0, 0.0), Vector3(0.0, 0.0, float(hole[3]) * 2.0), Vector3.UP])
	var floor_stone := Iron.new(_dice)
	floor_stone.daylight = HALL_DAYLIGHT
	var room := _hall.grow(1.0)
	var across := roundi(room.size.x / FLOOR_M)
	var down := roundi(room.size.z / FLOOR_M)
	var at := func(i: int, j: int) -> Vector3:
		var x := room.position.x + room.size.x * i / across
		var z := room.position.z + room.size.z * j / down
		return Vector3(x, float(ground.call(x, z)) + FLOOR_LIFT_M, z)
	for i in across:
		for j in down:
			var ends: Array[Vector3] = [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			var up := (ends[3] - ends[0]).cross(ends[1] - ends[0]).normalized()
			var look := floor_stone.pour(Iron.Scan.CRACKED if _dice.randf() < 0.4 else Iron.Scan.STAINED)
			var of := Vector2(room.size.x / across, room.size.z / down)
			var points := PackedInt32Array()
			for k in 4:
				points.append(floor_stone.point(ends[k], up, Vector3.RIGHT, Vector3.BACK, Vector2(of.x if k in [1, 2] else 0.0, of.y if k > 1 else 0.0), of, look))
			floor_stone.quad(points[0], points[1], points[2], points[3])
	floor_stone.show(self, 0.0, Iron.concrete())
	_litter(at, across, down, rows.filter(func(row: Dictionary) -> bool: return String(row["kind"]) == "channel").map(PipeSweep.frames))


## Drains across the floor, and the thin plates that the magnet dropped on its way. All of it lies flat.
func _litter(at: Callable, across: int, down: int, channels: Array) -> void:
	var iron := Iron.new(_dice)
	iron.daylight = HALL_DAYLIGHT
	for j in range(3, down, 7):
		for i in across:
			var from: Vector3 = (at.call(i, j) as Vector3) + Vector3.UP * 0.02
			var to: Vector3 = (at.call(i + 1, j) as Vector3) + Vector3.UP * 0.02
			iron.flat(from - Vector3.BACK * 0.3, to - from, Vector3.BACK * 0.6, Vector3.UP, iron.tone(Iron.Rivets.GRID, Iron.Paint.IRON))
	for k in LITTER:
		var spot: Vector3 = at.call(_dice.randi_range(1, across - 1), _dice.randi_range(1, down - 1))
		spot += Vector3(_dice.randf_range(-1.4, 1.4), 0.03, _dice.randf_range(-1.4, 1.4))
		if _over(channels, spot) or _over(channels, spot + Vector3.UP * 4.0):
			continue
		var x := Vector3.RIGHT.rotated(Vector3.UP, _dice.randf() * TAU) * _dice.randf_range(0.3, 1.1)
		var y := x.rotated(Vector3.UP, 1.4) * _dice.randf_range(0.4, 0.9)
		var paint: Iron.Paint = [Iron.Paint.TEAL, Iron.Paint.ORANGE, Iron.Paint.PRIMER, Iron.Paint.IRON][k & 3]
		iron.torn(spot, spot + x, spot + y + Vector3.UP * _dice.randf_range(0.0, 0.14), spot + x * 0.7 + y * 1.1, Vector3.UP, paint)
	iron.show(self, IRON_RANGE_M)


## A model of the kit at its place, or on the plinth it was given.
func prop(row: Dictionary) -> void:
	var model := (load(MODELS + String(row["model"]) + ".glb") as PackedScene).instantiate() as Node3D
	model.position = Vector3(row["at"][0], row["at"][1] + row.get("plinth_m", 0.0), row["at"][2])
	model.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for k in view.mesh.get_surface_count():
			var bare := view.mesh.surface_get_material(k) as BaseMaterial3D
			if SpillwayScenery.W1_PBR_SETS.has(bare.resource_name):
				view.set_surface_override_material(k, SpillwayScenery.w1_pbr_material(bare.resource_name))
	ClearViewProps.mark(model)
	add_child(model)
	var fire := model.find_child("FireGlow", true, false) as Node3D
	if fire != null:
		_fires.append([model.transform * (fire.position + Vector3.FORWARD * FIRE_OUT_M), model.basis * Vector3.FORWARD])


## A lattice mast with a cast ball on top for the harpoon.
func post(row: Dictionary) -> void:
	_dice.seed = hash(String(row["id"]))
	var at := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var foot := Vector3(at.x, float(row["from_y"]), at.z)
	var iron := Iron.new(_dice)
	var yellow := Iron.Paint.YELLOW
	iron.laced(foot, at - Vector3.UP * 1.2, Vector3.RIGHT, Vector3.BACK, 0.9, yellow)
	iron.box(foot + Vector3.UP * 0.12, Vector3(1.1, 0.12, 1.1), Basis(), Iron.Paint.IRON, Iron.Rivets.GRID)
	var line := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in 13:
		var turn := lerpf(0.06, PI - 0.06, k / 12.0)
		line.append(at - Vector3.UP * cos(turn) * 1.3)
		radii.append(sin(turn) * 1.3)
	iron.round_bar(line, radii, 24, yellow)
	iron.round_bar(PackedVector3Array([at - Vector3.UP * 0.22, at + Vector3.UP * 0.22]), PackedFloat32Array([1.42, 1.42]), 24, Iron.Paint.IRON)
	iron.show(self)


func _channel_among(row: Dictionary, ground: Callable, rows: Array) -> void:
	channel(row, ground, _others(row, rows), _below(row, rows))


func channel(row: Dictionary, ground: Callable, others: Array, below := []) -> void:
	_dice.seed = hash(String(row["id"]))
	var path := _from_wall(PipeSweep.frames(row))
	var lanes := _drawn_lanes(row, PipeSweep.lanes(path, row.get("sheet", false)))
	var courses := floori(float(path.size() - 1) / COURSE)
	var skin := Iron.new(_dice)
	var iron := Iron.new(_dice)
	var bed := Iron.new(_dice)
	_banked = row.has("back")
	_stripe = Iron.Paint.YELLOW if String(row.get("tint", "")) == "moves" else Iron.Paint.CREAM
	var middles := others.map(func(other: Array) -> Array: return other.slice(0, other.size(), MIDDLE_STEP))
	var sides := middles.map(func(middle: Array) -> float: return _side(middle, path[0].at))
	var gone := func(p: Vector3) -> bool:
		if _open(row, others, p):
			return true
		for k in middles.size():
			if _side(middles[k], p) * float(sides[k]) < 0.0:
				return true
		return false
	for c in courses:
		var first := c * COURSE
		var last := path.size() - 1 if c == courses - 1 else first + COURSE
		for pile: Iron in [skin, iron, bed]:
			pile.daylight = _daylight(path[first].at + Vector3.UP)
		skin.sheet = float(row.get("sheet", false))
		_course(skin, iron, path, lanes, c, first, last, gone, ground)
		iron.outside = true
		_rib(iron, path[first], gone)
		if c == courses - 1:
			_rib(iron, path[last], gone)
		if row.has("skirt_to"):
			for side: float in [-1.0, 1.0]:
				bed.daylight = _daylight(_widest(path[first], side) + path[first].right * side)
				_side_wall(bed, path[first], path[last], side, float(row["skirt_to"]), PROUD_M)
		elif _over(others, path[first].at) or _over(others, path[last].at):
			if posmod(first, PipeSweep.BAY) == 0:
				_rods(iron, path[first], gone)
		elif posmod(first, PipeSweep.BAY) == 0 and first + PipeSweep.BAY < path.size():
			var next := path[first + PipeSweep.BAY]
			if _over(below, path[first].at, FLIGHT_M, path[first].half) or _over(below, next.at, FLIGHT_M, next.half):
				_edge_girders(iron, path[first], next)
			else:
				_truss_bay(iron, path[first], next, ground)
		iron.outside = false
		if posmod(c + 1, CHUNK) == 0 or c == courses - 1:
			skin.show(self)
			iron.show(self, IRON_RANGE_M, Iron.bleached() if _banked else Iron.steel())
			skin = Iron.new(_dice)
			iron = Iron.new(_dice)
	bed.show(self, 0.0, Iron.concrete())
	if row.has("hem_to"):
		var run_out := Iron.new(_dice)
		_hem(run_out, PipeSweep.hem(path, float(row["hem_to"])))
		run_out.show(self)
	var back := PipeSweep.back(row, path)
	if not back.is_empty():
		var bank := Iron.new(_dice)
		_bank(bank, back)
		_end_band(bank, back, float(row["back"][1]))
		bank.show(self, 0.0, Iron.bleached())
	if row.get("stilts", false):
		for bent in PipeSweep.bents(path, ground):
			var legs := Iron.new(_dice)
			_bent(legs, bent)
			legs.show(self, IRON_RANGE_M)


## Where balls have rolled a channel's steel bare and where its water lies. A row whose best line is not where a ball
## settles by itself names both: "rubbed" and "water" are [metres right of the middle, half the width].
static func _drawn_lanes(row: Dictionary, lanes: Array[Vector4]) -> Array[Vector4]:
	var rubbed: Array = row.get("rubbed", [])
	var water: Array = row.get("water", [])
	for i in lanes.size():
		if not rubbed.is_empty():
			lanes[i].x = rubbed[0]
			lanes[i].y = rubbed[1]
		if not water.is_empty():
			lanes[i].z = water[0]
			lanes[i].w = water[1]
	return lanes


## The run-out beside a low floor or the bank behind a wall, as the ball rolls on it: two triangles to a plate.
func _hem(iron: Iron, tris: Array, paint := Iron.Paint.IRON) -> void:
	_plates(iron, tris, iron.tone(Iron.Rivets.EDGE, paint))


## The bank behind a wall, one plate after another. A cream course runs along its top and one comes down it every so often:
## they follow its shape, so a ball at its foot sees where it lies flat enough to roll up.
func _bank(iron: Iron, tris: Array) -> void:
	var strips := PipeSweep.BACK_PARTS
	for k in range(0, tris.size(), 2):
		var down := (k >> 1) % strips
		var on := (k >> 1) / strips
		var band := down == 0 or on % BAND_EVERY == BAND_EVERY - 1
		_plates(iron, tris.slice(k, k + 2), iron.tone(Iron.Rivets.EDGE, Iron.Paint.CREAM if band else Iron.Paint.TEAL))


## The band at the free end, over the first `upto` metres of the bank.
func _end_band(iron: Iron, tris: Array, upto: float) -> void:
	for k in range(0, tris.size(), PipeSweep.BACK_PARTS * 2):
		if float(tris[k][3]) >= upto:
			return
		var low: Array = tris[k + PipeSweep.BACK_PARTS * 2 - 2]
		var far: Array = tris[k + PipeSweep.BACK_PARTS * 2 - 1]
		var near_top: Vector3 = tris[k][0]
		var far_top: Vector3 = tris[k + 1][2]
		var near_foot: Vector3 = low[1]
		var far_foot: Vector3 = far[1]
		var out := (far_top - near_top).cross(Vector3.UP).normalized()
		out *= END_BAND_PROUD_M * signf(out.dot(near_foot - near_top + far_foot - far_top))
		var near_low := near_top + (near_foot - near_top).limit_length(END_BAND_M)
		var far_low := far_top + (far_foot - far_top).limit_length(END_BAND_M)
		_plates(iron, [[near_top + out, near_low + out, far_low + out], [near_top + out, far_low + out, far_top + out]],
			iron.tone(Iron.Rivets.EDGE, Iron.Paint.CREAM))


func _plates(iron: Iron, tris: Array, tone: Color) -> void:
	for k in range(0, tris.size(), 2):
		var corners := [tris[k][0], tris[k][1], tris[k][2], tris[k + 1][2]]
		var out: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0])
		if out.length_squared() < 0.0001:
			out = (corners[3] - corners[0]).cross(corners[2] - corners[0])
		out = out.normalized() * signf(out.y)
		var along: Vector3 = (Vector3.UP if absf(out.y) < 0.5 else Vector3.FORWARD).slide(out).normalized()
		var across := out.cross(along)
		var ring := corners.map(func(p: Vector3) -> int:
			var rel: Vector3 = p - corners[0]
			return iron.point(p, out, along, across, Vector2(rel.dot(along), rel.dot(across)), Vector2(PipeSweep.STEP_M, PipeSweep.STEP_M), tone))
		iron.quad(ring[0], ring[1], ring[2], ring[3])


## A channel that starts in a doorway starts behind the wall.
func _from_wall(path: Array[PipeSweep.Frame]) -> Array[PipeSweep.Frame]:
	var room := _hall.grow(0.5)
	if path.size() < COURSE * 3 or not _hall.has_point(path[COURSE].at + Vector3.UP * 3.0):
		return path
	var skip := 0
	while skip < COURSE and not room.has_point(path[skip].at + Vector3.UP * 3.0):
		skip += 1
	return path.slice(skip)


## Whether another channel runs below, no further than `reach` down and `aside` from its edge.
static func _over(others: Array, p: Vector3, reach := CLEAR_M, aside := 0.0) -> bool:
	for path: Array[PipeSweep.Frame] in others:
		for f in path:
			var rel := p - f.at
			if rel.y > 0.0 and rel.y < reach and Vector2(rel.x, rel.z).length() < f.half + aside:
				return true
	return false


## A pair of rods from the lips up to the roof.
func _rods(iron: Iron, f: PipeSweep.Frame, gone: Callable) -> void:
	for side: float in [-1.0, 1.0]:
		var lip := _spot(f, _reach(f, side) * side).at + f.right * side * 0.2
		var top := Vector3(lip.x, _hall.end.y + 0.6, lip.z)
		if top.y - lip.y > 1.0 and not bool(gone.call(lip)):
			iron.round_bar(PackedVector3Array([lip, top]), PackedFloat32Array([ROD_M, ROD_M]), 8, Iron.Paint.IRON)
			iron.box(lip, Vector3(0.22, 0.16, 0.22), Basis(), Iron.Paint.IRON, Iron.Rivets.NONE)


## Where a channel has no floor: a hole cut for a grate, or the room of a channel it opens into. (`channel` also leaves out
## all that lies past the middle of that one, seen from where this one starts.)
static func _open(row: Dictionary, others: Array, p: Vector3) -> bool:
	for hole: Array in row.get("holes", []):
		if absf(p.x - float(hole[0])) <= float(hole[2]) and absf(p.z - float(hole[1])) <= float(hole[3]):
			return true
	return others.any(func(path: Array) -> bool: return PipeSweep.holds(path, p))


## Metres right of the middle of the nearest piece of a channel.
static func _side(path: Array, p: Vector3) -> float:
	var best: PipeSweep.Frame = path[0]
	for f: PipeSweep.Frame in path:
		if f.at.distance_squared_to(p) < best.at.distance_squared_to(p):
			best = f
	return (p - best.at).dot(best.right)


## From the middle to the lip, along the plate.
static func _reach(f: PipeSweep.Frame, side: float) -> float:
	return PipeSweep.flat(f, side) + PipeSweep.foot(f, side) * (PipeSweep.BANK + 1.0)


static func _spot(f: PipeSweep.Frame, s: float) -> Spot:
	var side := -1.0 if s < 0.0 else 1.0
	var r := PipeSweep.foot(f, side)
	var past := absf(s) - PipeSweep.flat(f, side)
	var lean := clampf(past / r, 0.0, PipeSweep.BANK) if r > 0.001 else 0.0
	var x := absf(s)
	var y := 0.0
	if past > 0.0:
		var up_lip := maxf(0.0, past - r * PipeSweep.BANK)
		x = PipeSweep.flat(f, side) + r * sin(lean) + up_lip * cos(PipeSweep.BANK)
		y = r * (1.0 - cos(lean)) + up_lip * sin(PipeSweep.BANK)
	var out := Spot.new()
	out.at = f.at + f.right * side * x + f.up * y
	out.out = f.up * cos(lean) - f.right * side * sin(lean)
	out.across = f.right * cos(lean) + f.up * side * sin(lean)
	return out


## One course of plates, and the thick edge that carries their lips.
func _course(skin: Iron, iron: Iron, path: Array[PipeSweep.Frame], lanes: Array[Vector4], c: int, first: int,
		last: int, open: Callable, ground: Callable) -> void:
	var mid := path[(first + last) >> 1]
	var cuts := _strakes(mid, c)
	for k in cuts.size() - 1:
		var wide := _across(mid, cuts[k + 1]) - _across(mid, cuts[k])
		var side := signf(cuts[k] + cuts[k + 1])
		var tone := iron.tone(Iron.Rivets.EDGE, Iron.Paint.TEAL)
		var under := Iron.shell(iron.tone(Iron.Rivets.EDGE, Iron.Paint.IRON, 0.6))
		if _banked:
			# Seen from a yard, with its back to the light: every fourth course is a cream band.
			under = Iron.shell(iron.tone(Iron.Rivets.EDGE, Iron.Paint.CREAM if (c & 3) == 0 else Iron.Paint.TEAL))
		var edge := k == 0 or k == cuts.size() - 2
		if edge and PipeSweep.foot(mid, side) > 1.2:
			tone.a = (_stripe if ((c >> 1) & 1) == 0 else Iron.Paint.TEAL) / 8.0
		var of := Vector2(path[last].run - path[first].run, wide)
		var cols := maxi(1, ceili(wide / 0.9)) if PipeSweep.foot(mid, side) > 0.3 else 1
		var top := []
		var low := []
		for i in range(first, last + 1):
			var f := path[i]
			for j in cols + 1:
				var s := _across(f, lerpf(cuts[k], cuts[k + 1], float(j) / cols))
				var spot := _spot(f, s)
				var uv := Vector2(f.run - path[first].run, wide * j / cols)
				if _hall.grow(6.0).has_point(spot.at):
					var laid := float(ground.call(spot.at.x, spot.at.z)) + LAID_M
					if spot.at.y < laid:
						spot.at.y = laid
						spot.out = Vector3.UP
						spot.across = Vector3(spot.across.x, 0.0, spot.across.z).normalized()
				top.append(skin.ridden(spot.at, spot.out, f.forward, spot.across, uv, of, tone, f.run, s, lanes[i]))
				low.append(iron.point(spot.at - spot.out * SKIN_M, -spot.out, f.forward, spot.across, uv, of, under))
		for i in last - first:
			for j in cols:
				var a := i * (cols + 1) + j
				var b := a + cols + 1
				if open.call((skin.at[top[a]] + skin.at[top[b + 1]]) * 0.5):
					continue
				skin.quad(top[a], top[b], top[b + 1], top[a + 1])
				iron.quad(low[a], low[b], low[b + 1], low[a + 1])
	for side: float in [-1.0, 1.0]:
		_rim(iron, path, first, last, side, c, open)


## Where the seams between plates lie across a course, as shares of the way from the middle to a lip. Flat ground is
## cut in even strakes, shifted by half on every other course; a wall is cut where its curve starts and ends.
static func _strakes(f: PipeSweep.Frame, c: int) -> PackedFloat32Array:
	var left := -PipeSweep.flat(f, -1.0)
	var right := PipeSweep.flat(f, 1.0)
	var out := PackedFloat32Array([left])
	var count := maxi(1, roundi((right - left) / STRAKE_M))
	var gap := (right - left) / count
	var shift := gap * 0.5 if (c & 1) == 1 and count > 1 else 0.0
	for k in range(0 if shift > 0.0 else 1, count):
		out.append(left + shift + gap * k)
	out.append(right)
	for side: float in [-1.0, 1.0]:
		var curve := PipeSweep.foot(f, side) * PipeSweep.BANK
		if PipeSweep.foot(f, side) <= 0.3:
			continue
		var parts := maxi(1, roundi(curve / STRAKE_M))
		var ends := range(1, parts + 1).map(func(k: int) -> float: return side * (PipeSweep.flat(f, side) + curve * k / parts))
		ends.append(side * _reach(f, side))
		for end: float in ends:
			out.insert(0 if side < 0.0 else out.size(), end)
	for k in out.size():
		out[k] /= _reach(f, out[k])
	return out


## Metres from the middle for a share of the way to the lip on that side.
static func _across(f: PipeSweep.Frame, share: float) -> float:
	return share * _reach(f, share)


## A rolled angle along the lip: a flat top that a crew could stand on, and a deep face outside. Where the ramp is `low`
## the face is painted too, because it is what a ball sees that comes from the side.
func _rim(iron: Iron, path: Array[PipeSweep.Frame], first: int, last: int, side: float, c: int, open := Callable(), low := false) -> void:
	var paint := Iron.Paint.TEAL if ((c >> 1) & 1) == 1 else Iron.Paint.IRON if low else _stripe
	var tone := iron.tone(Iron.Rivets.ROWS, paint)
	var face := Iron.shell(iron.tone(Iron.Rivets.EDGE, paint if low else Iron.Paint.TEAL, 0.9))
	var length := path[last].run - path[first].run
	# Corners of the profile, metres out from the lip and up along it.
	var outline: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.0, 0.10), Vector2(0.42, 0.10), Vector2(0.42, -0.62), Vector2(0.36, -0.62),
		Vector2(0.36, -0.02), Vector2(0.05, -0.02)]
	var inside := Iron.shell(iron.tone(Iron.Rivets.NONE, Iron.Paint.TEAL, 0.6))
	for k in outline.size() - 1:
		var wide: float = (outline[k + 1] - outline[k]).length()
		var turn: Vector2 = (outline[k + 1] - outline[k]).normalized()
		var of := Vector2(length, wide)
		var ring := []
		for i in range(first, last + 1):
			var f := path[i]
			var lip := _spot(f, _reach(f, side) * side)
			var up := lip.across * side
			var away := -lip.out
			for j in 2:
				var corner: Vector2 = outline[k + j]
				ring.append(iron.point(lip.at + away * corner.x + up * corner.y, up * turn.x - away * turn.y, f.forward,
					away * turn.x + up * turn.y, Vector2(f.run - path[first].run, wide * j), of,
					tone if k < 2 else face if k == 2 else inside))
		for i in last - first:
			if open.is_valid() and open.call(_spot(path[first + i], _reach(path[first + i], side) * side).at):
				continue
			iron.quad(ring[i * 2], ring[i * 2 + 2], ring[i * 2 + 3], ring[i * 2 + 1])


## A T-shaped rib under the plates, from lip to lip.
func _rib(iron: Iron, f: PipeSweep.Frame, gone: Callable) -> void:
	var left := -_reach(f, -1.0)
	var right := _reach(f, 1.0)
	var steps := maxi(2, ceili((right - left) / 1.3))
	var web := iron.tone(Iron.Rivets.EDGE, Iron.Paint.IRON, 0.9 if _banked else 0.62)
	var foot := iron.tone(Iron.Rivets.ROWS, Iron.Paint.IRON, 1.0 if _banked else 0.7)
	for k in steps:
		var a := _spot(f, lerpf(left, right, float(k) / steps))
		var b := _spot(f, lerpf(left, right, float(k + 1) / steps))
		var a_top := a.at - a.out * SKIN_M
		var b_top := b.at - b.out * SKIN_M
		var a_low := a.at - a.out * (SKIN_M + RIB_M)
		var b_low := b.at - b.out * (SKIN_M + RIB_M)
		if gone.call(a_low) or gone.call(b_low):
			continue
		for way: float in [-1.0, 1.0]:
			var off := f.forward * way
			iron.mitred(a_top + off * 0.02, b_top + off * 0.02, b_low + off * 0.02, a_low + off * 0.02, off, web)
			iron.flat(a_low + off * 0.13, b_low - a_low, off * -0.13, a.out, foot)
		iron.flat(a_low - f.forward * 0.13 - a.out * 0.025, b_low - a_low, f.forward * 0.26, -a.out, foot)


## A plate girder outside each lip, where nothing may hang under the floor.
func _edge_girders(iron: Iron, a: PipeSweep.Frame, b: PipeSweep.Frame) -> void:
	for side: float in [-1.0, 1.0]:
		var drop := Vector3.DOWN * EDGE_GIRDER_M * 0.5
		var from := _spot(a, _reach(a, side) * side).at + a.right * side * 0.7 + drop
		var to := _spot(b, _reach(b, side) * side).at + b.right * side * 0.7 + drop
		iron.bar(from, to, Vector3.UP, 0.5, EDGE_GIRDER_M)
		iron.gusset(from, to - from, a.right * side, 0.9, EDGE_GIRDER_M * 0.8)


## One bay of the two trusses that carry the channel, with the frame that keeps them apart. Where the ground is too
## near for a truss the upper chords alone run on.
func _truss_bay(iron: Iron, a: PipeSweep.Frame, b: PipeSweep.Frame, ground: Callable) -> void:
	var deep := PipeSweep.room_for_truss(a, ground) and PipeSweep.room_for_truss(b, ground)
	var tops := []
	var lows := []
	for side: float in [-1.0, 1.0]:
		var top_a := PipeSweep.chord(a, side)
		var top_b := PipeSweep.chord(b, side)
		iron.bar(top_a, top_b, Vector3.UP, 0.34, 0.40)
		tops.append([top_a, top_b])
		if not deep:
			continue
		var low_a := top_a + Vector3.DOWN * PipeSweep.TRUSS_M
		var low_b := top_b + Vector3.DOWN * PipeSweep.TRUSS_M
		lows.append([low_a, low_b])
		var out := (top_b - top_a).cross(Vector3.UP).normalized()
		var mid_low := (low_a + low_b) * 0.5
		iron.bar(low_a, low_b, Vector3.UP, 0.34, 0.36)
		iron.bar(top_a, mid_low, out, 0.26, 0.24)
		iron.bar(mid_low, top_b, out, 0.26, 0.24)
		iron.bar(top_a, low_a, out, 0.22, 0.22)
		iron.bar(top_b, low_b, out, 0.22, 0.22)
		iron.gusset(top_a, top_b - top_a, out, 1.15, 0.72)
		iron.gusset(mid_low, low_b - low_a, out, 1.25, 0.70)
		iron.gusset(low_a, low_b - low_a, out, 0.80, 0.60)
	if deep:
		iron.bar(lows[0][0], lows[1][0], Vector3.UP, 0.24, 0.24)
		iron.strap(tops[0][0], lows[1][0], a.forward, 0.16)
		iron.strap(tops[1][0], lows[0][0], a.forward, 0.16)
		iron.strap(lows[0][0], lows[1][1], Vector3.UP, 0.14)
		iron.strap(lows[1][0], lows[0][1], Vector3.UP, 0.14)


## Two laced columns under a cross beam, braced against each other above the height a ball rolls through.
func _bent(iron: Iron, bent: PackedVector3Array) -> void:
	var side := Vector3(bent[2].x - bent[0].x, 0.0, bent[2].z - bent[0].z).normalized()
	var ahead := side.cross(Vector3.UP)
	for k: int in [0, 2]:
		iron.laced(bent[k], bent[k + 1], side, ahead, PipeSweep.LEG_M)
		iron.strap(bent[k] - ahead * 0.8 + Vector3.UP * 0.05, bent[k] + ahead * 0.8 + Vector3.UP * 0.05, Vector3.UP, 1.6)
	var beam := Vector3.UP * PipeSweep.BEAM_M * 0.5
	iron.bar(bent[1] + beam - side * 1.1, bent[3] + beam + side * 1.1, Vector3.UP, 0.5, PipeSweep.BEAM_M)
	var free := minf(bent[1].y - bent[0].y, bent[3].y - bent[2].y) - BRACE_FROM_M
	if free < 2.5:
		return
	var bays := maxi(1, roundi(free / (bent[2] - bent[0]).length()))
	for k in bays:
		var low := BRACE_FROM_M + free * k / bays
		var high := BRACE_FROM_M + free * (k + 1) / bays - 0.3
		var at := func(leg: int, up: float) -> Vector3: return bent[leg] + Vector3.UP * up
		iron.bar(at.call(0, low), at.call(2, high), ahead, 0.22, 0.26)
		iron.bar(at.call(2, low), at.call(0, high), ahead, 0.22, 0.26)
		iron.bar(at.call(0, low), at.call(2, low), Vector3.UP, 0.28, 0.32)


## A ramp of poured concrete: painted deck, an iron angle along each edge, and side walls of panels set back between
## piers, so that nothing stands out past the solid face.
func ramp(row: Dictionary) -> void:
	_dice.seed = hash(String(row["id"]))
	var path := PipeSweep.frames(row)
	var floor_y := float(row["skirt_to"])
	var deck := Iron.new(_dice)
	var walls := Iron.new(_dice)
	var iron := Iron.new(_dice)
	_stripe = Iron.Paint.CREAM
	for first in range(0, path.size() - 1, POUR):
		var last := mini(first + POUR, path.size() - 1)
		_deck(deck, path, first, last)
		for side: float in [-1.0, 1.0]:
			if path[first].run < LOW_SIDE_M:
				for from in range(first, last):
					_rim(iron, path, from, from + 1, side, from * 2, Callable(), true)
			else:
				for from in range(first, last, COURSE):
					_rim(iron, path, from, mini(from + COURSE, last), side, floori(float(from) / COURSE))
			_side_wall(walls, path[first], path[last], side, floor_y)
	_end_wall(walls, path[-1], floor_y)
	_rail(iron, PipeSweep.rail(row, path))
	deck.show(self, 0.0, Iron.concrete())
	walls.show(self, 0.0, Iron.concrete())
	iron.show(self, IRON_RANGE_M)


## Posts with a bar along their heads, one at half height and a kick plate at the foot.
func _rail(iron: Iron, feet: PackedVector3Array) -> void:
	if feet.size() < 2:
		return
	for part: Array in [[PipeSweep.RAIL_M, RAIL_BAR_M, Iron.Paint.CREAM], [PipeSweep.RAIL_M * 0.55, RAIL_BAR_M * 0.7, Iron.Paint.IRON]]:
		var line := PackedVector3Array()
		var radii := PackedFloat32Array()
		for foot in feet:
			line.append(foot + Vector3.UP * (float(part[0]) - RAIL_BAR_M))
			radii.append(part[1])
		iron.round_bar(line, radii, 8, part[2])
	for i in feet.size():
		if posmod(i, RAIL_POST) == 0 or i == feet.size() - 1:
			iron.bar(feet[i] - Vector3.UP * 0.4, feet[i] + Vector3.UP * (PipeSweep.RAIL_M - RAIL_BAR_M), Vector3.BACK, 0.2, 0.2)
		if i > 0:
			iron.bar(feet[i - 1] + Vector3.UP * 0.18, feet[i] + Vector3.UP * 0.18, Vector3.UP, 0.08, 0.32, Iron.Paint.TEAL)


## The high end of a ramp stands as a wall of its own, in bays like the building's.
func _end_wall(walls: Iron, f: PipeSweep.Frame, floor_y: float) -> void:
	var left := _spot(f, -_reach(f, -1.0)).at
	var right := _spot(f, _reach(f, 1.0)).at
	var tall := minf(left.y, right.y) - 0.3 - floor_y
	if tall < 1.0:
		return
	var long := Vector3(right.x - left.x, 0.0, right.z - left.z)
	var bays := maxi(1, roundi(long.length() / BAY_M))
	walls.daylight = _daylight(Vector3(f.at.x, floor_y + 3.0, f.at.z) + f.forward * 3.0)
	for k in bays:
		var from := Vector3(left.x, floor_y, left.z) + long * k / bays
		var pier := long.normalized() * PIER_WIDE_M
		walls.flat(from, pier, Vector3.UP * tall, f.forward, walls.pour(Iron.Scan.BOARDS))
		walls.flat(from + pier - f.forward * 0.02, long / bays - pier, Vector3.UP * tall, f.forward, walls.pour(Iron.Scan.LAYERS, 0.9))
	walls.daylight = 1.0


func _deck(deck: Iron, path: Array[PipeSweep.Frame], first: int, last: int) -> void:
	var mid := path[(first + last) >> 1]
	var slabs := maxi(1, roundi(_reach(mid, 1.0) / 4.0))
	var parts := 1 if PipeSweep.foot(mid, 1.0) < 0.1 else 5
	for k in slabs:
		var look := deck.pour(Iron.Scan.STAINED if (k & 1) == 0 else Iron.Scan.CRACKED, 1.0, true)
		var of := Vector2(path[last].run - path[first].run, _reach(mid, 1.0) * 2.0 / slabs)
		var ends := PackedInt32Array()
		for i in range(first, last + 1):
			var f := path[i]
			for j in parts + 1:
				var s := _across(f, lerpf(-1.0, 1.0, (k + float(j) / parts) / slabs))
				var spot := _spot(f, s)
				ends.append(deck.ridden(spot.at, spot.out, f.forward, spot.across, Vector2(f.run - path[first].run, of.y * j / parts), of, look,
					f.run, s, Vector4(0.0, f.half * 0.34, _reach(f, 1.0), LOW_SIDE_M)))
		for i in last - first:
			for j in parts:
				var a := i * (parts + 1) + j
				deck.quad(ends[a], ends[a + parts + 1], ends[a + parts + 2], ends[a + 1])


## The place farthest out on that side. A bank rolled past upright has it below its lip.
static func _widest(f: PipeSweep.Frame, side: float) -> Vector3:
	var out := Vector3(f.right.x, 0.0, f.right.z).normalized() * side
	var best := _spot(f, _reach(f, side) * side).at
	for k in 12:
		var p := _spot(f, _reach(f, side) * side * k / 12.0).at
		if (p - best).dot(out) > 0.0:
			best = p
	return best


func _side_wall(walls: Iron, a: PipeSweep.Frame, b: PipeSweep.Frame, side: float, floor_y: float, proud := 0.0) -> void:
	var out := a.right * side
	var pier := 0.7
	var lip_a := _widest(a, side)
	var lip_b := _widest(b, side)
	var length := lip_a.distance_to(lip_b)
	for part: Vector3 in [Vector3(0.0, pier, 0.0), Vector3(pier, length, 0.3)]:
		var near := lip_a.lerp(lip_b, part[0] / length) + out * (proud - part[2])
		var far := lip_a.lerp(lip_b, part[1] / length) + out * (proud - part[2])
		if maxf(near.y, far.y) <= floor_y + 0.05:
			continue
		var low_near := Vector3(near.x, floor_y, near.z)
		var low_far := Vector3(far.x, floor_y, far.z)
		var along := (low_far - low_near).normalized()
		var of := Vector2(low_near.distance_to(low_far), maxf(near.y, far.y) - floor_y)
		var look := walls.pour(Iron.Scan.BOARDS if part[2] == 0.0 else Iron.Scan.LAYERS, 1.0 if part[2] == 0.0 else 0.85)
		var up := Vector3.UP
		walls.quad(walls.point(low_near, out, along, up, Vector2.ZERO, of, look), walls.point(low_far, out, along, up, Vector2(of.x, 0.0), of, look),
			walls.point(far, out, along, up, Vector2(of.x, far.y - floor_y), of, look), walls.point(near, out, along, up, Vector2(0.0, near.y - floor_y), of, look))
		if part[2] > 0.0:
			for corner: Array in [[low_near, near, along], [low_far, far, -along]]:
				var foot: Vector3 = corner[0]
				var lip: Vector3 = corner[1]
				if lip.y - floor_y > 0.1:
					walls.flat(foot, lip - foot, out * float(part[2]), corner[2], Iron.shell(walls.pour(Iron.Scan.BOARDS, 0.8)))


## A wall or a roof of the building, told apart by the side it is thinnest on.
func slab(row: Dictionary) -> void:
	_dice.seed = hash(String(row["id"]))
	var size := Vector3(row["size"][0], row["size"][1], row["size"][2])
	var turn := Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0))))
	var middle := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var stone := Iron.new(_dice)
	var iron := Iron.new(_dice)
	var glass := Iron.new(_dice)
	if size.y < minf(size.x, size.z):
		_roof(stone, iron, middle, size, turn)
	else:
		var long := turn.x * size.x if size.x >= size.z else turn.z * size.z
		var thin := turn.z * size.z if size.x >= size.z else turn.x * size.x
		for way: float in [-1.0, 1.0]:
			_wall(stone, iron, glass, middle - long * 0.5 - Vector3.UP * size.y * 0.5 + thin * way * 0.5, long, size.y, thin.normalized() * way,
				thin.length() * 0.5)
			var end := middle + long * way * 0.5 - thin * 0.5 - Vector3.UP * size.y * 0.5
			stone.flat(end, thin, Vector3.UP * size.y, long * way, stone.pour(Iron.Scan.BOARDS))
			stone.flat(middle - long * 0.5 - thin * 0.5 + Vector3.UP * way * size.y * 0.5, long, thin, Vector3.UP * way, stone.pour(Iron.Scan.STAINED))
		if middle.y - size.y * 0.5 > _hall.position.y + DOOR_M:
			_lintel(iron, middle - long * 0.5 - Vector3.UP * size.y * 0.5, long, thin)
	stone.show(self, 0.0, Iron.concrete())
	iron.show(self, IRON_RANGE_M)
	glass.show(self, IRON_RANGE_M, Iron.glass())


## The plate girder that carries a wall over a doorway: a riveted web on both faces, stiffened, and flanges under and
## over it. `corner` is the lower end of the middle of the wall.
func _lintel(iron: Iron, corner: Vector3, long: Vector3, thin: Vector3) -> void:
	var along := long.normalized()
	var deep := clampf(long.length() * 0.06, 0.9, 1.7)
	var bays := maxi(2, roundi(long.length() / 1.9))
	for way: float in [-1.0, 1.0]:
		var out := thin.normalized() * way
		var foot := corner + thin * 0.5 * way + out * 0.12
		iron.daylight = _daylight(foot + out * 2.0)
		for k in bays:
			iron.flat(foot + long * k / bays, long / bays, Vector3.UP * deep, out, iron.tone(Iron.Rivets.EDGE, Iron.Paint.PRIMER))
		for k in bays + 1:
			iron.bar(foot + long * k / bays + out * 0.06, foot + long * k / bays + out * 0.06 + Vector3.UP * deep, out, 0.16, 0.12)
		for y: float in [0.05, deep]:
			iron.bar(foot + out * 0.1 + Vector3.UP * y, foot + long + out * 0.1 + Vector3.UP * y, Vector3.UP, 0.42, 0.1)
	iron.flat(corner - thin * 0.5 - thin.normalized() * 0.3 - Vector3.UP * 0.01, along * long.length(), thin + thin.normalized() * 0.6, Vector3.DOWN,
		iron.tone(Iron.Rivets.ROWS, Iron.Paint.PRIMER, 0.8))


## One face of a wall from its lower corner: piers flush with the solid face, bays set back between them, and a tall
## steel window in every bay that has the height for one. The window stands `core` behind the face, in the middle of
## the wall, where the other face has its side of the same one.
func _wall(stone: Iron, iron: Iron, glass: Iron, corner: Vector3, long: Vector3, tall: float, out: Vector3, core: float) -> void:
	var along := long.normalized()
	var length := long.length()
	var up := Vector3.UP
	var bays := maxi(1, roundi(length / BAY_M))
	var step := length / bays
	var daylight := _daylight(corner + long * 0.5 + up * tall * 0.5 + out * 2.0)
	stone.daylight = daylight
	iron.daylight = daylight
	if step < PIER_WIDE_M * 3.0:
		stone.flat(corner, long, up * tall, out, stone.pour(Iron.Scan.LAYERS))
		return
	for k in bays + 1:
		var from := clampf(step * k - PIER_WIDE_M * 0.5, 0.0, length)
		var to := clampf(step * k + PIER_WIDE_M * 0.5, 0.0, length)
		stone.flat(corner + along * from, along * (to - from), up * tall, out, stone.pour(Iron.Scan.BOARDS))
		for edge: float in ([to] if k == 0 else [from] if k == bays else [from, to]):
			stone.flat(corner + along * edge, -out * INSET_M, up * tall, along * (1.0 if edge == to else -1.0), stone.pour(Iron.Scan.BOARDS, 0.7))
	for band: Vector2 in ([Vector2(tall - 0.95, 0.95), Vector2(0.0, 0.7)] if tall > 14.0 else []):
		var deep := out * 0.1
		stone.flat(corner + deep + up * band.x, long, up * band.y, out, stone.pour(Iron.Scan.STAINED))
		stone.flat(corner + up * (band.x if band.x > 1.0 else band.y), long, deep, Vector3.DOWN if band.x > 1.0 else Vector3.UP, stone.pour(Iron.Scan.STAINED, 0.7))
	for k in bays:
		var at := corner + along * (step * k + PIER_WIDE_M * 0.5) - out * INSET_M
		var wide := step - PIER_WIDE_M
		if tall < 14.0:
			stone.flat(at, along * wide, up * tall, out, stone.pour(Iron.Scan.LAYERS, 0.85))
			continue
		var sill := tall * SILL
		var head := tall * HEAD
		stone.flat(at, along * wide, up * sill, out, stone.pour(Iron.Scan.LAYERS, 0.9))
		stone.flat(at + up * head, along * wide, up * (tall - head), out, stone.pour(Iron.Scan.LAYERS, 0.8))
		var deep := out * (core - INSET_M)
		stone.flat(at - deep + up * sill, along * wide, out * core, Vector3.UP, stone.pour(Iron.Scan.STAINED))
		stone.flat(at - deep + up * head, along * wide, deep, Vector3.DOWN, stone.pour(Iron.Scan.STAINED, 0.7))
		for side: float in [0.0, 1.0]:
			stone.flat(at - deep + up * sill + along * wide * side, deep, up * (head - sill), along * (1.0 - 2.0 * side), stone.pour(Iron.Scan.BOARDS, 0.8))
		if daylight < 1.0:
			_sunlit.append([at + up * sill, along * wide, up * (head - sill), -out])
		_window(iron, glass, daylight < 1.0, at - deep + up * sill, along * wide, up * (head - sill), out, k)


## One side of a window: small panes in a steel grid. A pane's number comes from its place, so both sides of the wall
## agree which are broken and one sees through.
func _window(iron: Iron, glass: Iron, lit: bool, corner: Vector3, wide: Vector3, tall: Vector3, out: Vector3, bay: int) -> void:
	var across := maxi(2, roundi(wide.length() / 1.25))
	var high := maxi(2, roundi(tall.length() / 1.45))
	for i in across:
		for j in high:
			var number := float(posmod(hash("%s %d %d %d" % [name, bay, i, j]), 9973)) / 9973.0
			if number < MISSING:
				continue
			glass.flat(corner + wide * i / across + tall * j / high + out * 0.02, wide / across, tall / high, out, glass.pane(lit, number))
	for i in across + 1:
		var thick := 0.26 if i in [0, across] else 0.12
		iron.strap(corner + wide * i / across + out * 0.05, corner + wide * i / across + tall + out * 0.05, out, thick, Iron.Paint.TEAL)
	for j in high + 1:
		iron.strap(corner + tall * j / high + out * 0.055, corner + tall * j / high + wide + out * 0.055, out, 0.24 if j in [0, high] else 0.12, Iron.Paint.TEAL)


func _roof(stone: Iron, iron: Iron, middle: Vector3, size: Vector3, turn: Basis) -> void:
	var across := maxi(1, roundi(size.x / 6.0))
	var down := maxi(1, roundi(size.z / 6.0))
	var x := turn.x * size.x / across
	var z := turn.z * size.z / down
	var corner := middle - turn * (size * 0.5)
	iron.daylight = _daylight(middle - Vector3.UP * 3.0)
	for i in across:
		for j in down:
			var at := corner + x * i + z * j
			stone.flat(at + Vector3.UP * size.y, x, z, Vector3.UP, stone.pour(Iron.Scan.CRACKED if _dice.randf() < 0.3 else Iron.Scan.STAINED))
			stone.flat(at, x, z, Vector3.DOWN, stone.pour(Iron.Scan.BOARDS, 0.8 * iron.daylight))
	for way: float in [-1.0, 1.0]:
		var side := turn.x * way
		stone.flat(middle + side * size.x * 0.5 - turn.z * size.z * 0.5 - Vector3.UP * size.y * 0.5, turn.z * size.z, Vector3.UP * size.y, side, stone.pour(Iron.Scan.BOARDS))
		side = turn.z * way
		stone.flat(middle + side * size.z * 0.5 - turn.x * size.x * 0.5 - Vector3.UP * size.y * 0.5, turn.x * size.x, Vector3.UP * size.y, side, stone.pour(Iron.Scan.BOARDS))
	for j in down + 1:
		var at := corner + z * clampf(j, 0.04, down - 0.04) - Vector3.UP * 0.3
		iron.bar(at, at + turn.x * size.x, Vector3.UP, 0.32, 0.6)


## A concrete splash wall: smooth towards the water, ribbed behind, on lattice towers.
func screen(row: Dictionary, ground: Callable) -> void:
	_dice.seed = hash(String(row["id"]))
	var middle := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var half := Vector3(row["size"][0], row["size"][1], row["size"][2]) * 0.5
	var slab := Iron.new(_dice)
	var iron := Iron.new(_dice)
	var bays := maxi(1, roundi(half.x * 2.0 / 7.5))
	var rows := maxi(1, roundi(half.y * 2.0 / 6.0))
	var step := Vector3(half.x * 2.0 / bays, half.y * 2.0 / rows, 0.0)
	var corner := middle - half
	for k in bays:
		for n in rows:
			var at := corner + Vector3(step.x * k, step.y * n, 0.0)
			slab.flat(at, Vector3(step.x, 0.0, 0.0), Vector3(0.0, step.y, 0.0), Vector3.FORWARD, slab.pour(Iron.Scan.LAYERS if posmod(k + n, 3) != 0 else Iron.Scan.STAINED))
			slab.flat(at + Vector3(0.0, 0.0, half.z * 2.0), Vector3(step.x, 0.0, 0.0), Vector3(0.0, step.y, 0.0), Vector3.BACK, slab.pour(Iron.Scan.BOARDS, 0.8))
	for y: float in [-half.y, half.y]:
		slab.flat(middle + Vector3(-half.x, y, -half.z), Vector3(half.x * 2.0, 0.0, 0.0), Vector3(0.0, 0.0, half.z * 2.0), Vector3(0.0, y, 0.0), slab.pour(Iron.Scan.BOARDS))
	for x: float in [-half.x, half.x]:
		slab.flat(middle + Vector3(x, -half.y, -half.z), Vector3(0.0, 0.0, half.z * 2.0), Vector3(0.0, half.y * 2.0, 0.0), Vector3(x, 0.0, 0.0), slab.pour(Iron.Scan.BOARDS))
	for k in bays + 1:
		var x := corner.x + step.x * k
		iron.bar(Vector3(x, middle.y - half.y, middle.z + half.z + 0.45), Vector3(x, middle.y + half.y, middle.z + half.z + 0.45), Vector3.BACK, 0.5, 0.9)
		if posmod(k, 3) != 0:
			continue
		var z := middle.z + half.z + 0.9
		var foot := Vector3(x, float(ground.call(x, z)), z)
		var sections := maxi(1, roundi((middle.y - half.y - foot.y) / 9.0))
		var head := Vector3(x, middle.y - half.y + 1.0, z)
		for n in sections:
			iron.laced(foot.lerp(head, float(n) / sections), foot.lerp(head, float(n + 1) / sections), Vector3.RIGHT, Vector3.BACK, 1.6)
	for y: float in [-0.7, 0.0, 0.7]:
		iron.bar(middle + Vector3(-half.x, half.y * y, half.z + 1.0), middle + Vector3(half.x, half.y * y, half.z + 1.0), Vector3.UP, 0.4, 0.5)
	slab.show(self, 0.0, Iron.concrete())
	iron.show(self, IRON_RANGE_M)


## A skylight on a sloping iron tray. The glass and its crossed orange bars hang from `view`, which goes when the ball
## breaks it. The tray stays.
func skylight(row: Dictionary, view: MeshInstance3D) -> void:
	_dice.seed = hash(String(row["id"]))
	var path := PipeSweep.frames(row)
	view.mesh = null
	var tray := Iron.new(_dice)
	var bars := Iron.new(_dice)
	var panes := Iron.new(_dice)
	var a := path[0]
	var b := path[path.size() - 1]
	var orange := Iron.Paint.ORANGE
	for side: float in [-1.0, 1.0]:
		for i in path.size() - 1:
			var p := path[i].at + path[i].right * side * a.half
			var q := path[i + 1].at + path[i + 1].right * side * a.half
			tray.flat(Vector3(p.x, a.at.y - 0.05, p.z), Vector3(q.x - p.x, 0.0, q.z - p.z), Vector3.UP * maxf(0.12, q.y - a.at.y), a.right * side,
				tray.tone(Iron.Rivets.ROWS, Iron.Paint.TEAL))
			bars.bar(p + path[i].up * 0.02, q + path[i].up * 0.02, path[i].up, 0.24, 0.1, orange, 1.0)
	tray.flat(b.at - b.right * b.half - Vector3.UP * (b.at.y - a.at.y), b.right * b.half * 2.0, Vector3.UP * (b.at.y - a.at.y), b.forward,
		tray.tone(Iron.Rivets.ROWS, Iron.Paint.TEAL))
	for share: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var f := path[roundi(share * (path.size() - 1))]
		bars.bar(f.at - f.right * f.half, f.at + f.right * f.half, f.up, 0.18, 0.08, orange, 1.0)
	for turn: float in [-1.0, 1.0]:
		for half in 2:
			var from := path[half * (path.size() - 1) / 2]
			var to := path[(half + 1) * (path.size() - 1) / 2]
			bars.bar(from.at - from.right * from.half * turn, to.at + to.right * to.half * turn, from.up, 0.3, 0.09, orange, 1.0)
	for i in path.size() - 1:
		for k in PANES:
			var f := path[i]
			var next := path[i + 1]
			var wide := f.right * f.half * 2.0 / PANES
			panes.flat(f.at - f.right * f.half + wide * k + f.up * 0.01, next.at - f.at, wide, f.up, panes.tone(Iron.Rivets.NONE, orange))
	tray.show(self)
	bars.show(view)
	panes.show(view, 0.0, Iron.glass())
	_skylights[String(row["id"])] = path


## Panes and bars fly on with the ball and fall. Nothing of it is solid.
func shatter(id: String, carried: Vector3) -> void:
	if not _skylights.has(id):
		return
	var path: Array[PipeSweep.Frame] = _skylights[id]
	WorksSound.one_shot("works_glass_burst", self, path[path.size() / 2].at)
	for i in SHARDS:
		var f := path[_dice.randi_range(0, path.size() - 1)]
		var piece := Iron.new(_dice)
		var x := Vector3(_dice.randf_range(0.4, 1.3), 0.0, _dice.randf_range(-0.3, 0.3))
		var y := Vector3(_dice.randf_range(-0.2, 0.2), 0.0, _dice.randf_range(0.25, 0.9))
		var glass := i % 4 != 0
		if glass:
			piece.flat(-(x + y) * 0.5, x, y, Vector3.UP, piece.tone(Iron.Rivets.NONE, Iron.Paint.ORANGE))
			piece.flat(-(x + y) * 0.5, x, y, Vector3.DOWN, piece.tone(Iron.Rivets.NONE, Iron.Paint.ORANGE))
		else:
			piece.strap(-x * 1.4, x * 1.4, Vector3.UP, 0.2, Iron.Paint.ORANGE)
		var shard := BracedPlate.Shard.new()
		add_child(shard)
		shard.position = f.at + f.right * _dice.randf_range(-f.half, f.half) + f.up * 0.2
		shard.speed = carried * _dice.randf_range(0.15, 0.6) + Vector3(_dice.randf_range(-5.0, 5.0), _dice.randf_range(2.0, 9.0), _dice.randf_range(-4.0, 4.0))
		shard.spin = Vector3(_dice.randf_range(-9.0, 9.0), _dice.randf_range(-4.0, 4.0), _dice.randf_range(-9.0, 9.0))
		piece.show(shard, 0.0, Iron.glass() if glass else Iron.steel())


## A main the size of a house: rings of bent plates that lap over each other like the joints of a telescope, a band
## at every second lap. Where it meets another main sits a cast ball joint. An end that meets nothing is where the
## cutters went through, or the mouth of an `outlet`.
func main(row: Dictionary, ground: Callable, joined: bool, chimney: bool, outlet: bool) -> void:
	_dice.seed = hash(String(row["id"]))
	var from := Vector3(row["from"][0], row["from"][1], row["from"][2])
	var to := Vector3(row["to"][0], row["to"][1], row["to"][2])
	var radius := float(row["radius"])
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.BACK).normalized()
	var up := side.cross(along)
	var rings := roundi(from.distance_to(to) / RING_M)
	var step := along * from.distance_to(to) / rings
	var shell := Iron.new(_dice)
	# A ball rolls up to an outlet and looks in: there the lining takes the light that the wet ground throws back.
	var lining := Iron.new(_dice) if outlet else shell
	for k in rings:
		var lap := radius + (0.0 if (k & 1) == 0 else 0.028)
		var paint := Iron.Paint.TEAL if not chimney else Iron.Paint.CREAM if k in [1, 2] else Iron.Paint.PRIMER
		if k == 0 and not joined:
			_ring(shell, from + step, -step, side, up, lap, k, paint, not (chimney or outlet) or row.get("torn", false), true, lining)
		else:
			_ring(shell, from + step * k, step, side, up, lap, k, paint, false, not joined and k < DARK_RINGS, lining)
		if (k & 1) == 1 or (chimney and k == 0):
			_band(shell, from + step * k, along, side, up, radius + 0.03, paint)
		if posmod(k + 1, CHUNK) == 0 or k == rings - 1:
			shell.show(self)
			shell = Iron.new(_dice)
	if not joined:
		var deep := from + step * minf(DARK_RINGS, rings if row.get("torn", false) else rings * 0.5)
		lining.round_bar(PackedVector3Array([deep, deep + along * 0.1]), PackedFloat32Array([radius - 0.04, radius - 0.04]), 32,
			Iron.Paint.TEAL if outlet else Iron.Paint.IRON, LINED * 0.5 if outlet else 0.0)
		if outlet:
			lining.show(self, 0.0, Iron.bleached())
		shell.show(self)
		shell = Iron.new(_dice)
	if joined:
		_joint(shell, from, radius * 1.07)
		shell.show(self)
	if outlet:
		_mouth(shell, from, along, side, up, radius)
		shell.show(self)
	var piers := Iron.new(_dice)
	for rest in PipeSweep.saddles(row, ground):
		var iron := Iron.new(_dice)
		var middle := from.lerp(to, clampf((rest[1] - from).dot(along) / from.distance_to(to), 0.0, 1.0))
		_band(iron, middle - along * 0.5, along, side, up, radius + 0.05)
		_band(iron, middle + along * 0.5, along, side, up, radius + 0.05)
		if rest.size() == 4:
			_bent(iron, rest)
		else:
			_pier(piers, rest, radius, along)
		iron.show(self, IRON_RANGE_M)
	piers.show(self, 0.0, Iron.concrete())


## A thick flange bolted round an open end, and the upright bars behind it that keep driftwood in the river.
func _mouth(shell: Iron, at: Vector3, along: Vector3, side: Vector3, up: Vector3, radius: float) -> void:
	var steps := 48
	var bolts := roundi(TAU * radius / BOLT_M)
	var face := shell.tone(Iron.Rivets.NONE, Iron.Paint.IRON, 0.9)
	var rim := shell.tone(Iron.Rivets.NONE, Iron.Paint.TEAL, 1.0)
	var lip := radius + LIP_M
	for k in steps:
		var a := side * cos(TAU * k / steps) + up * sin(TAU * k / steps)
		var b := side * cos(TAU * (k + 1) / steps) + up * sin(TAU * (k + 1) / steps)
		for end: float in [0.0, 1.0]:
			var back := along * LIP_M * end
			shell.mitred(at + back + a * (radius - 0.05), at + back + b * (radius - 0.05), at + back + b * lip, at + back + a * lip, along * (end * 2.0 - 1.0), face)
		shell.flat(at + a * lip, (b - a) * lip, along * LIP_M, a + b, rim)
		shell.flat(at + a * (radius - 0.05), (b - a) * (radius - 0.05), along * LIP_M, -a - b, face)
	for k in bolts:
		var out := side * cos(TAU * k / bolts) + up * sin(TAU * k / bolts)
		var head := at + out * (radius + LIP_M * 0.5)
		shell.round_bar(PackedVector3Array([head + along * 0.02, head - along * 0.09]), PackedFloat32Array([0.075, 0.075]), 6, Iron.Paint.PRIMER)
	for way: float in [-0.6, -0.2, 0.2, 0.6]:
		var half := up * sqrt(1.0 - way * way) * radius
		var foot := at + along * RACK_IN_M + side * way * radius
		shell.box(foot, Vector3(0.09, half.length(), 0.28), Basis(side, up, side.cross(up)), Iron.Paint.PRIMER, Iron.Rivets.NONE, 0.5)


## A block of concrete with battered top corners, as wide as the pipe it carries.
func _pier(piers: Iron, rest: PackedVector3Array, radius: float, along: Vector3) -> void:
	var level := Vector3(along.x, 0.0, along.z).normalized()
	var side := Vector3.UP.cross(level)
	var half := radius * 1.05
	var deep := level * PipeSweep.PIER_LONG_M
	var low := rest[0] - deep * 0.5 + Vector3.DOWN * 0.5
	var tall := Vector3.UP * (rest[1].y - low.y)
	for way: float in [-1.0, 1.0]:
		piers.flat(low - side * half + deep * (0.5 + way * 0.5), side * half * 2.0, tall, level * way, piers.pour(Iron.Scan.BOARDS))
		piers.flat(low + side * half * way, deep, tall, side * way, piers.pour(Iron.Scan.LAYERS))
	piers.flat(low + tall - side * half, side * half * 2.0, deep, Vector3.UP, piers.pour(Iron.Scan.STAINED))


## A ball of cast plates where two mains meet at an angle.
func _joint(shell: Iron, middle: Vector3, radius: float) -> void:
	var around := 8
	var high := 6
	var parts := 4
	for n in around:
		for m in high:
			var look := shell.tone(Iron.Rivets.EDGE, Iron.Paint.TEAL, 0.95)
			var of := Vector2(TAU * radius / around * sin(PI * (m + 0.5) / high), PI * radius / high)
			var ends := PackedInt32Array()
			for i in parts + 1:
				for j in parts + 1:
					var turn := TAU * (n + float(i) / parts) / around
					var fall := PI * (m + float(j) / parts) / high
					var out := Vector3(sin(fall) * cos(turn), cos(fall), sin(fall) * sin(turn))
					ends.append(shell.point(middle + out * radius, out, Vector3(-sin(turn), 0.0, cos(turn)),
						Vector3(cos(fall) * cos(turn), -sin(fall), cos(fall) * sin(turn)), Vector2(of.x * i / parts, of.y * j / parts), of, look))
			for i in parts:
				for j in parts:
					var a := i * (parts + 1) + j
					shell.quad(ends[a], ends[a + parts + 1], ends[a + parts + 2], ends[a + 1])


func _ring(shell: Iron, start: Vector3, along: Vector3, side: Vector3, up: Vector3, radius: float, k: int,
		paint: Iron.Paint, cut: bool, inside: bool, lining: Iron = null) -> void:
	if lining == null:
		lining = shell
	var x := along.normalized()
	var plates := maxi(4, roundi(TAU * radius / 3.2))
	var parts := 5
	var wide := TAU * radius / plates
	var of := Vector2(along.length() + 0.12, wide)
	for faced: float in ([1.0, -1.0] if inside else [1.0]):
		for n in plates:
			var pile := shell if faced > 0.0 else lining
			var lit := lining != shell
			var within := LINED * (1.0 - 0.1 * k) if lit else 0.5 / (k + 1.0)
			var look := pile.tone(Iron.Rivets.EDGE, paint if faced > 0.0 or lit else Iron.Paint.IRON, 0.95 if faced > 0.0 else within)
			var turn := TAU * (n + 0.5 * (k & 1)) / plates
			var ends := PackedInt32Array()
			for j in parts + 1:
				var angle := turn + TAU * j / plates / parts
				var out := side * cos(angle) + up * sin(angle)
				var round_way := up * cos(angle) - side * sin(angle)
				var reach := of.x
				if cut:
					reach *= 0.55 + 0.45 * sin(angle * 3.0 + 1.0) * sin(angle * 7.0) + 0.2 * sin(angle * 23.0)
				for end in 2:
					var s := reach * end
					ends.append(pile.point(start + x * s + out * (radius - (0.03 if faced < 0.0 else 0.0)), out * faced, x, round_way,
						Vector2(s, wide * j / parts), of, look))
			for j in parts:
				pile.quad(ends[j * 2], ends[j * 2 + 1], ends[j * 2 + 3], ends[j * 2 + 2])


## A rolled T round a main, where the ground pushes back.
func _band(shell: Iron, at: Vector3, along: Vector3, side: Vector3, up: Vector3, radius: float,
		paint := Iron.Paint.TEAL) -> void:
	var steps := 40
	var web := shell.tone(Iron.Rivets.NONE, paint, 0.7)
	var rim := shell.tone(Iron.Rivets.ROWS, paint, 1.0)
	for k in steps:
		var a := side * cos(TAU * k / steps) + up * sin(TAU * k / steps)
		var b := side * cos(TAU * (k + 1) / steps) + up * sin(TAU * (k + 1) / steps)
		for way: float in [-1.0, 1.0]:
			shell.flat(at + a * radius + along * way * 0.02, (b - a) * radius, a * 0.24, along * way, web)
		shell.flat(at + a * (radius + 0.24) - along * 0.13, (b - a) * (radius + 0.24), along * 0.26, a + b, rim)


## A bridge crane on lattice girders. What moves hangs from the crane's own moving parts.
func crane(row: Dictionary, built: Node3D) -> void:
	_dice.seed = hash(String(row["id"]))
	var rail_y := float(row["rail_y"])
	var rails: Array = row["rails_x"]
	var near := float(row["travel_z"][0]) - 4.0
	var far := float(row["travel_z"][1]) + 4.0
	var frame := Iron.new(_dice)
	for rail: float in rails:
		var inward := Vector3(signf(float(rails[0]) + float(rails[1]) - rail * 2.0), 0.0, 0.0)
		_girder(frame, Vector3(rail, rail_y - 0.7, near), Vector3(rail, rail_y - 0.7, far))
		for end: float in [near, far]:
			var foot := Vector3(rail, 0.1, end)
			var sections := roundi(rail_y / 12.0)
			for k in sections:
				frame.laced(foot + Vector3.UP * (rail_y - 5.0) * k / sections, foot + Vector3.UP * (rail_y - 5.0) * (k + 1) / sections,
					Vector3.RIGHT, Vector3.BACK, 1.6)
			var ahead := Vector3(0.0, 0.0, signf(near + far - end * 2.0))
			frame.bar(foot + Vector3.UP * (rail_y - 14.0), foot + ahead * 8.0 + Vector3.UP * (rail_y - 4.6), Vector3.RIGHT, 0.5, 0.5)
	frame.show(built)
	_bridge(row, built.get_node("Bridge"))
	_hook_block(built.hook)


## Two chords and a zigzag between them on either side, with a rail on top.
func _girder(frame: Iron, a: Vector3, b: Vector3) -> void:
	var deep := Vector3.DOWN * 4.0
	var bays := roundi(a.distance_to(b) / 4.4)
	for k in bays:
		var p := a.lerp(b, float(k) / bays)
		var q := a.lerp(b, float(k + 1) / bays)
		var mid := (p + q) * 0.5
		frame.bar(p, q, Vector3.UP, 0.55, 0.5)
		frame.bar(p + deep, q + deep, Vector3.UP, 0.5, 0.44)
		frame.bar(p, mid + deep, Vector3.RIGHT, 0.3, 0.3)
		frame.bar(mid + deep, q, Vector3.RIGHT, 0.3, 0.3)
		frame.gusset(p, q - p, Vector3.RIGHT, 1.5, 0.95)
		frame.gusset(mid + deep, q - p, Vector3.RIGHT, 1.5, 0.9)
	frame.box((a + b) * 0.5 + Vector3.UP * 0.33, Vector3(0.05, 0.08, a.distance_to(b) * 0.5), Basis.IDENTITY, Iron.Paint.IRON, Iron.Rivets.NONE)


func _bridge(row: Dictionary, bridge: Node3D) -> void:
	var y := float(row["rail_y"])
	var rails: Array = row["rails_x"]
	var x := float(row["x"])
	var drop := y - float(row["hook_y"])
	var steel := Iron.new(_dice)
	var yellow := Iron.Paint.YELLOW
	for z: float in [-1.35, 1.35]:
		var bays := roundi(absf(float(rails[1]) - float(rails[0])) / 5.0)
		for k in bays:
			steel.bar(Vector3(lerpf(rails[0], rails[1], float(k) / bays), y + 0.45, z), Vector3(lerpf(rails[0], rails[1], float(k + 1) / bays), y + 0.45, z),
				Vector3.UP, 0.6, 1.7, yellow)
			var post := Vector3(lerpf(rails[0], rails[1], float(k) / bays), y + 1.3, z * 1.2)
			steel.strap(post, post + Vector3.UP * 1.1, Vector3.RIGHT, 0.07, yellow)
		for high: float in [1.85, 2.4]:
			steel.strap(Vector3(rails[0], y + high, z * 1.2), Vector3(rails[1], y + high, z * 1.2), Vector3.BACK, 0.06, yellow)
	for rail: float in rails:
		steel.box(Vector3(rail, y + 0.05, 0.0), Vector3(0.38, 0.42, 2.6), Basis.IDENTITY, yellow)
		for z: float in [-2.0, 2.0]:
			steel.round_bar(PackedVector3Array([Vector3(rail - 0.14, y - 0.12, z), Vector3(rail + 0.14, y - 0.12, z)]),
				PackedFloat32Array([0.36, 0.36]), 16, Iron.Paint.IRON)
	# The trolley, its drum, and four falls of cable down to the block.
	steel.box(Vector3(x, y + 1.5, 0.0), Vector3(1.6, 0.16, 1.75), Basis.IDENTITY, yellow)
	for z: float in [-1.1, 1.1]:
		steel.box(Vector3(x, y + 2.0, z), Vector3(1.0, 0.45, 0.08), Basis.IDENTITY, yellow)
	var drum := PackedVector3Array()
	var fat := PackedFloat32Array()
	for k in 31:
		drum.append(Vector3(x, y + 2.25, lerpf(-1.0, 1.0, k / 30.0)))
		fat.append(0.62 if k in [0, 1, 29, 30] else 0.44 + 0.03 * (k % 2))
	steel.round_bar(drum, fat, 18, Iron.Paint.IRON)
	steel.box(Vector3(x + 1.1, y + 2.0, 0.5), Vector3(0.35, 0.35, 0.55), Basis.IDENTITY, Iron.Paint.TEAL)
	for corner in [Vector2(-0.42, -0.3), Vector2(0.42, -0.3), Vector2(-0.42, 0.3), Vector2(0.42, 0.3)]:
		steel.round_bar(PackedVector3Array([Vector3(x + corner.x, y + 2.1, corner.y), Vector3(x + corner.x, y - drop + 1.2, corner.y)]),
			PackedFloat32Array([0.045, 0.045]), 6, Iron.Paint.IRON)
	steel.show(bridge)


## The block at the end of the falls: two cheeks, sheaves between them, and a forged hook a ball could sit in.
func _hook_block(hook: Node3D) -> void:
	var steel := Iron.new(_dice)
	for z: float in [-0.42, 0.42]:
		steel.box(Vector3(0.0, 0.95, z), Vector3(0.85, 0.62, 0.05), Basis.IDENTITY, Iron.Paint.YELLOW, Iron.Rivets.GRID)
	for x: float in [-0.4, 0.4]:
		steel.round_bar(PackedVector3Array([Vector3(x, 1.1, -0.36), Vector3(x, 1.1, -0.06), Vector3(x, 1.1, 0.0), Vector3(x, 1.1, 0.06), Vector3(x, 1.1, 0.36)]),
			PackedFloat32Array([0.42, 0.42, 0.34, 0.42, 0.42]), 18, Iron.Paint.IRON)
	var line := PackedVector3Array([Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.05, 0.0)])
	var fat := PackedFloat32Array([0.17, 0.17])
	for k in 19:
		var turn := deg_to_rad(80.0 - 250.0 * k / 18.0)
		line.append(Vector3(cos(turn) * 0.62, -0.75 + sin(turn) * 0.62, 0.0))
		fat.append(0.17 + 0.12 * sin(PI * clampf(k / 18.0, 0.0, 1.0)) - (0.12 * (k - 14) / 4.0 if k > 14 else 0.0))
	steel.round_bar(line, fat, 12, Iron.Paint.IRON)
	steel.show(hook)
